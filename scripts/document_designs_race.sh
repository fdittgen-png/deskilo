#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Two people save the designs of one business at the same moment. pgTAP a_changed_document_is_not_overwritten runs in one transaction
# and cannot show it; here each side is its own psql process on CI's disposable database.
#   (A) the same document: the second WAITS, then is told what it is now, and the first one's stands;
#   (B) two different documents: the second WAITS, then is saved, and both stand;
#   (C) an app of before replaces the whole value, the new save of another document WAITS: both stand;
#   (D) an app of before replaces the whole value, the new save of the same document WAITS, then is told.
# A holder that never took its lock, or a contender that never waited, fails the script: nothing here can pass empty.
# Fresh ids per run; the database is disposable, so nothing is cleaned up.
set -euo pipefail
url=${1:?usage: document_designs_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
ws=$(uid); bob=$(uid); ada=$(uid)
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
select x, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', x || '@designs-race.test', '', now(), now(), now()
  from unnest(array['$bob', '$ada']::uuid[]) x;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, invoice_pdf_template)
values ('$ws', 'Designs race', 'FR', 'EUR', 'Europe/Paris', '$bob', '{"invoicePdfTemplate": true}', '{"footer": "Old"}');
insert into public.members (workspace_id, user_id, is_owner, is_admin, status)
values ('$ws', '$bob', true, true, 'active'), ('$ws', '$ada', true, true, 'active');
SQL

# save PERSON SEEN CHANGES: the save of today; old_save PERSON DESIGNS: that of an app of before
save() { echo "$(as "$1") select public.set_invoice_pdf_template_v2('$ws', gen_random_uuid(), '$2', '$3')::text;"; }
old_save() { echo "$(as "$1") select public.set_invoice_pdf_template('$ws', '$2');"; }
designs() { q "select $1 from public.workspaces where id = '$ws'"; }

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
  PGAPPNAME="designs-race-$name" psql "$url" -X -qAt -v ON_ERROR_STOP=1 -v VERBOSITY=verbose >"$scratch/$name.b" 2>&1 <<SQL &
begin;
$3
commit;
SQL
  contender=$!
  wait_lock "designs-race-$name" || { cat "$scratch/$name.b" >&2; exit 1; }
  touch "$scratch/go"
  wait "$holder" || { echo "::error::$name: the first failed" >&2; cat "$scratch/$name.a" >&2; exit 1; }
  wait "$contender" || true
  grep -qF -- "$4" "$scratch/$name.b" || { echo "::error::$name: the second did not say $4" >&2; cat "$scratch/$name.b" >&2; exit 1; }
}

race same "$(save "$bob" '{"design::invoice":{"footer":"Old"}}' '{"design::invoice":{"footer":"Bob"}}')" "$(save "$ada" '{"design::invoice":{"footer":"Old"}}' '{"design::invoice":{"footer":"Ada"}}')" changed_meanwhile
expect "the first one's invoice stands" "$(designs "invoice_pdf_template ->> 'footer'")" "Bob"
echo "the same document: the second waited and was told"

race other "$(save "$bob" '{"design::invoice":{"footer":"Bob"}}' '{"design::invoice":{"footer":"New"}}')" "$(save "$ada" '{"design::r1":null}' '{"design::r1":{"layout":"<new/>"}}')" 'design::r1'
expect "both stand" "$(designs "(invoice_pdf_template ->> 'footer') || ' ' || (invoice_pdf_template #>> '{layouts,r1}')")" "New <new/>"
echo "two documents: the second waited and both stand"

race older "$(old_save "$bob" '{"footer":"Older app"}')" "$(save "$ada" '{"design::quote":null}' '{"design::quote":{"body":"Quote"}}')" 'design::quote'
expect "both stand" "$(designs "(invoice_pdf_template ->> 'footer') || ' ' || (invoice_pdf_template #>> '{docs,quote,body}')")" "Older app Quote"
echo "an app of before and another document: the second waited and both stand"

race older_same "$(old_save "$bob" '{"footer":"Older app again"}')" "$(save "$ada" '{"design::invoice":{"footer":"Older app"}}' '{"design::invoice":{"footer":"Ada"}}')" changed_meanwhile
expect "what the app of before stored stands" "$(designs "invoice_pdf_template ->> 'footer'")" "Older app again"
echo "an app of before and the same document: the second waited and was told"
