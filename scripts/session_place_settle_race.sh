#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# An open class place settled from two connections at the same moment. pgTAP 959 runs in one transaction and cannot show
# it; here each side is its own psql process on CI's disposable database.
#   (I) the desk charges a place and keeps the transaction open; a second desk charges it too. It WAITS, then answers the
#       same invoice: one invoice is issued;
#   (P) one desk uses the person's pass, a second one charges the class. It WAITS, then is told the place is settled:
#       one class is taken and nothing is invoiced;
#   (C) the desk charges a place, the person cancels it in time. The cancellation WAITS, then credits the invoice whole.
# A holder that never took its lock, or a contender that never waited, fails the script: nothing here can pass empty.
# Fresh ids per run; the database is disposable, so nothing is cleaned up.
set -euo pipefail
url=${1:?usage: session_place_settle_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
ws=$(uid); owner=$(uid); boss=$(uid); login=$(uid); person=$(uid); service=$(uid); room=$(uid); teacher=$(uid); rate=$(uid)
charged=$(uid); mixed=$(uid); left=$(uid); product=$(uid)
scratch=$(mktemp -d)
cleanup() {
  local original_status=$?
  rm -rf "$scratch"
  exit "$original_status"
}
trap cleanup EXIT
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
as() { echo "select set_config('request.jwt.claims', '{\"sub\":\"$1\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', true); set local role authenticated;"; }
psql "$url" -X -q -v ON_ERROR_STOP=1 <<SQL
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select id::uuid, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', id || '@settle-race.test', '', now(), now(), now()
  from (values ('$owner'), ('$login')) v(id);
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, default_locale)
values ('$ws', 'Settle race', 'FR', 'EUR', 'Europe/Paris', '$owner',
        '{"invoicing": true, "standaloneInvoicing": true, "invoiceCreditNotes": true, "services": true, "sessions": true, "sessionPasses": true}',
        '{"member": ["makeReservations"]}', 'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau',
        'Pézenas', '34120', '4 avenue de Castelnau, 34120 Pézenas', 'fr');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now() where id = '$ws';
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  ('$boss', '$ws', '$owner', true, true, 'active', '2026-01-01'), ('$person', '$ws', '$login', false, false, 'active', '2026-01-01');
update public.profiles set display_name = 'Person', street = '1 rue X', postal_code = '75001', city = 'Paris', country_code = 'FR'
 where id in ('$owner', '$login');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values ('$rate', '$ws', 'Normal 20 %', 20, 'S', true, true, '2000-01-01') on conflict do nothing;
insert into public.services (id, workspace_id, name, price_cents, vat_rate_id, duration_minutes, offered_as, usual_capacity, delivery)
values ('$service', '$ws', 'Yin yoga', 2000, '$rate', 60, 'class', 12, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values ('$room', '$ws', 'Studio', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values ('$teacher', '$ws', 'Ana');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values ('$ws', '$teacher', '$service');
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state,
                             offered_price_minor, currency)
select id::uuid, '$ws', '$service', '$teacher', '$room', date_trunc('day', now()) + make_interval(days => 3, hours => h),
       date_trunc('day', now()) + make_interval(days => 3, hours => h + 1), 12, 'single', 'scheduled', 2000, 'EUR'
  from (values ('$charged', 9), ('$mixed', 11), ('$left', 13)) v(id, h);
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, category_ids, price_minor, currency)
values ('$product', '$ws', 'session_pass', 'Ten classes', 10, 180, '{}', 16000, 'EUR');
SQL
# the desk books the person into the three classes before they hold a pass, so every place is open
for class in "$charged" "$mixed" "$left"; do
  q "begin; $(as "$owner") select public.book_session_once('$ws', '$(uid)', '$class', '$person')::text; commit;" >/dev/null
done
q "insert into public.session_entitlements (workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until, state,
     source_kind, granted_by_member_id, grant_reason)
   values ('$ws', '$person', '$product', '{\"kind\": \"session_pass\", \"name\": \"Ten classes\", \"sessions\": 10, \"category_ids\": []}',
     10, current_date - 1, current_date + 60, 'active', 'grant', '$boss', 'race')"
place() { q "select id from public.session_bookings where session_id = '$1' and member_id = '$person'"; }
settle() { echo "select public.session_place_settle_v1('$ws', '$(uid)', '$(place "$1")', '$2')::text;"; }
invoices() { q "select count(*) from public.invoices where workspace_id = '$ws' and credit_of_invoice_id is null"; }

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
# race NAME CONTENDER_LOGIN HOLDER CONTENDER: the owner runs the holder and keeps the transaction open; the contender must
# be seen waiting on a lock. Its answer, or its refusal, is in $scratch/NAME.b afterwards.
race() {
  local name=$1 a b
  rm -f "$scratch/ready"
  psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/$name.a" 2>&1 <<SQL &
begin;
$(as "$owner")
$3
reset role;
\! touch '$scratch/ready'
select pg_sleep(3);
commit;
SQL
  a=$!
  wait_marker "$scratch/ready" || { cat "$scratch/$name.a" >&2; exit 1; }
  PGAPPNAME="settle-race-$name" psql "$url" -X -qAt >"$scratch/$name.b" 2>&1 <<SQL &
\set VERBOSITY verbose
begin;
$(as "$2")
$4
commit;
SQL
  b=$!
  wait_lock "settle-race-$name" || { cat "$scratch/$name.b" >&2; exit 1; }
  wait "$a" || { echo "::error::the holder of $name failed" >&2; cat "$scratch/$name.a" >&2; exit 1; }
  wait "$b" || true
}
invoice_in() { grep -o '"invoice_id": "[^"]*"' "$1" | head -1; }

# (I) two desks charge one place
race invoice "$owner" "$(settle "$charged" invoice)" "$(settle "$charged" invoice)"
expect "both desks name one invoice" "$(invoice_in "$scratch/invoice.b")" "$(invoice_in "$scratch/invoice.a")"
expect "one invoice was issued" "$(invoices)" "1"
echo "invoice: the second desk waited and answered the first one's invoice"

# (P) a pass and an invoice for one place
race pass "$owner" "$(settle "$mixed" pass)" "$(settle "$mixed" invoice)"
expect "the second desk is told" "$(grep -c 'ERROR: *DKO14' "$scratch/pass.b")" "1"
expect "one class was taken" "$(q "select sessions_left from public.session_entitlements where member_id = '$person' and unit = 'session'")" "9"
expect "nothing more was invoiced" "$(invoices)" "1"
echo "pass: the pass paid the place, the invoice was refused"

# (C) a charge, and the person cancels in time
race cancel "$login" "$(settle "$left" invoice)" \
  "select public.cancel_session_booking('$ws', '$(uid)', '$(place "$left")')::text;"
expect "the place is cancelled" "$(q "select state from public.session_bookings where session_id = '$left'")" "cancelled"
expect "its invoice is credited whole" "$(q "select sum(total_cents) from public.invoices i where i.workspace_id = '$ws'
  and (i.id = (select paid_ref from public.session_bookings where session_id = '$left')
       or i.credit_of_invoice_id = (select paid_ref from public.session_bookings where session_id = '$left'))")" "0"
echo "cancel: the cancellation waited for the invoice and credited it"
