#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Two classes, or a class and a credit note, take their share of one pass at the same moment. pgTAP 995 and 996 run in one
# transaction and cannot show it; here each side is its own psql process on CI's disposable database.
#   (U) a person is booking a class with a pass of three sold at 100.00 and keeps the transaction open; they book another
#       class. The second booking WAITS on the pass, then takes the share of the second class: 33.33 and 33.33;
#   (C) 20.00 of the pass are being credited; the person books a third class. The booking WAITS on the pass, then takes
#       what the credit left: 13.34. The three classes and the credit are the 100.00 of the line.
# A holder that never took its lock, or a contender that never waited, fails the script: nothing here can pass empty.
# Fresh ids per run; the database is disposable, so nothing is cleaned up.
set -euo pipefail
url=${1:?usage: session_sale_share_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
ws=$(uid); owner=$(uid); person=$(uid); service=$(uid); room=$(uid); teacher=$(uid)
first=$(uid); second=$(uid); third=$(uid); product=$(uid)
scratch=$(mktemp -d)
cleanup() {
  local original_status=$?
  rm -rf "$scratch"
  exit "$original_status"
}
trap cleanup EXIT
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
as_owner="select set_config('request.jwt.claims', '{\"sub\":\"$owner\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', true); set local role authenticated;"
psql "$url" -X -q -v ON_ERROR_STOP=1 <<SQL
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('$owner', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$owner@share-race.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, vat_regime, vat_id, legal_id,
                               street, city, postal_code, address, default_locale)
values ('$ws', 'Share race', 'FR', 'EUR', 'Europe/Paris', '$owner',
        '{"services": true, "sessions": true, "sessionPasses": true, "invoicing": true, "standaloneInvoicing": true, "invoiceCreditNotes": true}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pezenas', '34120', '4 avenue de Castelnau, 34120 Pezenas', 'fr');
update public.workspaces set vat_regime_confirmed_at = now() where id = '$ws';
delete from public.validation_policies where workspace_id = '$ws';
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values ('$person', '$ws', '$owner', true, true, 'active', '2026-01-01');
update public.profiles set display_name = 'Person', street = '1 rue X', postal_code = '75001', city = 'Paris', country_code = 'FR' where id = '$owner';
insert into public.vat_rates (workspace_id, label, percent, category, is_default, active, valid_from)
values ('$ws', 'Normal 20 %', 20, 'S', true, true, '2000-01-01') on conflict do nothing;
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery)
values ('$service', '$ws', 'Yin yoga', 2000, 60, 'class', 12, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values ('$room', '$ws', 'Studio', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values ('$teacher', '$ws', 'Ana');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values ('$ws', '$teacher', '$service');
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state,
                             offered_price_minor, currency)
select id::uuid, '$ws', '$service', '$teacher', '$room', date_trunc('day', now()) + make_interval(days => 3, hours => h),
       date_trunc('day', now()) + make_interval(days => 3, hours => h + 1), 12, 'single', 'scheduled', 2000, 'EUR'
  from (values ('$first', 9), ('$second', 11), ('$third', 13)) v(id, h);
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, category_ids, price_minor, currency)
values ('$product', '$ws', 'session_pass', 'Three classes', 3, 180, '{}', 10000, 'EUR');
begin;
$as_owner
select public.session_entitlement_sell_v1('$ws', '$(uid)', '$person', '$product', 'settled', null);
commit;
insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, status)
select '$ws', source_invoice_id, 10000, 'exact', 'confirmed' from public.session_entitlements where workspace_id = '$ws' and source_kind = 'sale';
SQL
invoice=$(q "select source_invoice_id from public.session_entitlements where workspace_id = '$ws' and source_kind = 'sale'")
line=$(q "select lines #>> '{0,commercial,line_id}' from public.invoices where id = '$invoice'")
book() { echo "select public.book_session_once('$ws', '$(uid)', '$1', '$person')::text;"; }
credit() { echo "select public.issue_invoice_credit_note_v1('$ws', '$invoice', '$(uid)', '[{\"line_id\": \"$line\", \"quantity\": \"$1\"}]'::jsonb)::text;"; }
worth() { q "select coalesce(sum(amount_minor), 0) from public.session_sale_allocations where session_id = '$1'"; }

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
# race NAME HOLDER CONTENDER: the holder runs its statement and keeps its transaction open; the contender runs its own,
# must be seen waiting on a lock, and must then go through.
race() {
  local name=$1 a b
  rm -f "$scratch/ready"
  psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/$name.a" 2>&1 <<SQL &
begin;
$as_owner
$2
reset role;
\! touch '$scratch/ready'
select pg_sleep(3);
commit;
SQL
  a=$!
  wait_marker "$scratch/ready" || { cat "$scratch/$name.a" >&2; exit 1; }
  PGAPPNAME="share-race-$name" psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/$name.b" 2>&1 <<SQL &
begin;
$as_owner
$3
commit;
SQL
  b=$!
  wait_lock "share-race-$name" || { cat "$scratch/$name.b" >&2; exit 1; }
  wait "$a" || { echo "::error::the holder of $name failed" >&2; cat "$scratch/$name.a" >&2; exit 1; }
  wait "$b" || { echo "::error::the contender of $name failed" >&2; cat "$scratch/$name.b" >&2; exit 1; }
}

# (U) two classes at once
race uses "$(book "$first")" "$(book "$second")"
expect "the first class has its share" "$(worth "$first")" "3333"
expect "the second class has the share of a second one" "$(worth "$second")" "3333"
expect "each booking took one class from the pass" "$(q "select sessions_left from public.session_entitlements where workspace_id = '$ws' and source_kind = 'sale'")" "1"
echo "uses: the second booking waited for the pass and took the next share"

# (C) a credit under way, then a class
race credit "$(credit 0.2)" "$(book "$third")"
expect "the third class has what the credit left" "$(worth "$third")" "1334"
expect "the first two keep theirs" "$(worth "$first") $(worth "$second")" "3333 3333"
echo "credit: the booking waited for the credit note and took the 13.34 it left"
