#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Two people save one supplier at the same moment. pgTAP 1464 runs in one transaction and cannot show it; here each side is its
# own psql process on CI's disposable database.
#   (A) the same value of the supplier: the second WAITS, then is told what it is now, and the first one's stands;
#   (B) two different values: the second WAITS, then is saved, and both stand;
#   (C) the terms and the address, which are one row: the same as (B);
#   (D) two contacts are made the preferred one: the second WAITS, then is saved, and one is preferred;
#   (E) the same value of one contact: the second WAITS, then is told.
# A holder that never took its lock, or a contender that never waited, fails the script: nothing here can pass empty.
# Fresh ids per run; the database is disposable, so nothing is cleaned up.
set -euo pipefail
url=${1:?usage: supplier_seen_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
ws=$(uid); bob=$(uid); ada=$(uid); supplier=$(uid); jo=$(uid); mia=$(uid)
scratch=$(mktemp -d)
cleanup() {
  local original_status=$?
  touch "$scratch/go"
  rm -rf "$scratch"
  exit "$original_status"
}
trap cleanup EXIT
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
# as PERSON: what follows in the transaction runs as that person
as() { echo "select set_config('request.jwt.claims', '{\"sub\":\"$1\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', true); set local role authenticated;"; }
psql "$url" -X -q -v ON_ERROR_STOP=1 <<SQL
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select x, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', x || '@supplier-race.test', '', now(), now(), now()
  from unnest(array['$bob', '$ada']::uuid[]) x;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
values ('$ws', 'Supplier race', 'FR', 'EUR', 'Europe/Paris', '$bob', '{"services": true, "supplyExpenses": true, "supplierContacts": true}');
insert into public.members (workspace_id, user_id, is_owner, is_admin, status)
values ('$ws', '$bob', true, true, 'active'), ('$ws', '$ada', true, true, 'active');
insert into public.suppliers (id, workspace_id, supplier_number, name, street, city) values ('$supplier', '$ws', '1', 'Race', 'Old', 'Old');
insert into public.supplier_contacts (id, workspace_id, supplier_id, name, role_id, email)
select x.id, '$ws', '$supplier', x.name, (select id from public.supplier_contact_roles where workspace_id = '$ws' and code = 'other'), x.name || '@race.test'
  from (values ('$jo'::uuid, 'jo'), ('$mia'::uuid, 'mia')) x(id, name);
SQL

# save PERSON SEEN CHANGES, terms PERSON SEEN CHANGES, contact PERSON CONTACT SEEN CHANGES
save() { echo "$(as "$1") select public.save_supplier_v2('$ws', '$supplier', gen_random_uuid(), '$2', '$3')::text;"; }
terms() { echo "$(as "$1") select public.save_supplier_terms_v2('$ws', '$supplier', gen_random_uuid(), '$2', '$3')::text;"; }
contact() { echo "$(as "$1") select public.supplier_contact_save_v2('$ws', '$2', gen_random_uuid(), '$3', '$4')::text;"; }
supplier() { q "select $1 from public.suppliers where id = '$supplier'"; }

wait_marker() {
  local i=0
  while (( i < 100 )); do [[ -e "$1" ]] && return 0; sleep 0.1; ((i+=1)); done
  echo "::error::holder did not take its lock" >&2; return 1
}
wait_lock() {
  local i=0 result
  while (( i < 100 )); do
    result=$(q "select count(*) from pg_stat_activity where application_name = '$1' and wait_event_type = 'Lock'")
    [[ "$result" != 0 ]] && return 0
    sleep 0.1; ((i+=1))
  done
  echo "::error::contender did not wait on a lock: $1" >&2; return 1
}
# race NAME HOLDER CONTENDER WANT: the first keeps its transaction open until the second waits for it, twenty seconds at most.
# WANT is what the second says at its end: a part of its answer, or of its refusal.
race() {
  local name=$1 holder contender
  rm -f "$scratch/ready" "$scratch/go"
  psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/$name.a" 2>&1 <<SQL &
begin;
$2
\! touch '$scratch/ready'
\! i=0; while [ ! -e '$scratch/go' ] && [ \$i -lt 200 ]; do sleep 0.1; i=\$((i+1)); done
commit;
SQL
  holder=$!
  wait_marker "$scratch/ready" || { cat "$scratch/$name.a" >&2; exit 1; }
  PGAPPNAME="supplier-race-$name" psql "$url" -X -qAt -v ON_ERROR_STOP=1 -v VERBOSITY=verbose >"$scratch/$name.b" 2>&1 <<SQL &
begin;
$3
commit;
SQL
  contender=$!
  wait_lock "supplier-race-$name" || { cat "$scratch/$name.b" >&2; exit 1; }
  touch "$scratch/go"
  wait "$holder" || { echo "::error::$name: the first failed" >&2; cat "$scratch/$name.a" >&2; exit 1; }
  wait "$contender" || true
  grep -qF -- "$4" "$scratch/$name.b" || { echo "::error::$name: the second did not say $4" >&2; cat "$scratch/$name.b" >&2; exit 1; }
}

race same "$(save "$bob" '{"street":"Old"}' '{"street":"Bob"}')" "$(save "$ada" '{"street":"Old"}' '{"street":"Ada"}')" changed_meanwhile
expect "the first one's address stands" "$(supplier street)" "Bob"
echo "the same value: the second waited and was told"

race other "$(save "$bob" '{"street":"Bob"}' '{"street":"New"}')" "$(save "$ada" '{"city":"Old"}' '{"city":"New"}')" '"city": "New"'
expect "both stand" "$(supplier "street || ' ' || city")" "New New"
echo "two different values: the second waited and both stand"

race days "$(save "$bob" '{"city":"New"}' '{"city":"Lyon"}')" "$(terms "$ada" '{"order_lead_days":null}' '{"order_lead_days":5}')" '"order_lead_days": 5'
expect "the address and the days stand" "$(supplier "city || ' ' || order_lead_days")" "Lyon 5"
echo "the address and the terms: the second waited and both stand"

race preferred "$(contact "$bob" "$jo" '{"preferred":false}' '{"preferred":true}')" "$(contact "$ada" "$mia" '{"preferred":false}' '{"preferred":true}')" '"preferred": true'
expect "one contact is preferred" "$(q "select string_agg(name, ',') from public.supplier_contacts where supplier_id = '$supplier' and preferred")" "mia"
echo "two preferred contacts: the second waited and one is preferred"

race phone "$(contact "$bob" "$jo" '{"phone":""}' '{"phone":"1"}')" "$(contact "$ada" "$jo" '{"phone":""}' '{"phone":"2"}')" changed_meanwhile
expect "the first one's number stands" "$(q "select phone from public.supplier_contacts where id = '$jo'")" "1"
echo "the same value of a contact: the second waited and was told"
