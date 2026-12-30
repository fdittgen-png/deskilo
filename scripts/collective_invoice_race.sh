#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# A collective invoice paid from two connections at the same moment. pgTAP 1537 runs in one transaction and cannot show it; here each
# side is its own psql process on CI's disposable database.
#   (L) the collective invoice is paid and the transaction stays open; the hold of an appointment in it ends meanwhile. The run that
#       ends holds WAITS, then finds the deposit paid: the appointment is confirmed, nothing is credited;
#   (T) two people record a payment of one collective invoice, each a half. The second WAITS, then completes it: the pass is valid.
# A holder that never took its lock, or a contender that never waited, fails the script. Fresh ids per run; nothing is cleaned up.
set -euo pipefail
url=${1:?usage: collective_invoice_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
ws=$(uid); owner=$(uid); boss=$(uid); login=$(uid); person=$(uid); service=$(uid); teacher=$(uid); rate=$(uid); product=$(uid)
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
select id::uuid, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', id || '@collective-race.test', '', now(), now(), now()
  from (values ('$owner'), ('$login')) v(id);
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, default_locale)
values ('$ws', 'Collective race', 'FR', 'EUR', 'Europe/Paris', '$owner',
        '{"invoicing": true, "standaloneInvoicing": true, "invoiceCreditNotes": true, "invoiceSettlement": true, "services": true, "sessions": true, "sessionPasses": true, "sessionAppointments": true}',
        '{"member": ["makeReservations"]}', 'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau',
        'Pézenas', '34120', '4 avenue de Castelnau, 34120 Pézenas', 'fr');
update public.workspaces set vat_regime_confirmed_at = now() where id = '$ws';
delete from public.validation_policies where workspace_id = '$ws';
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  ('$boss', '$ws', '$owner', true, true, 'active', '2026-01-01'), ('$person', '$ws', '$login', false, false, 'active', '2026-01-01');
update public.profiles set display_name = 'Person', street = '1 rue X', postal_code = '75001', city = 'Paris', country_code = 'FR'
 where id in ('$owner', '$login');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values ('$rate', '$ws', 'Normal 20 %', 20, 'S', true, true, '2000-01-01') on conflict do nothing;
insert into public.services (id, workspace_id, name, price_cents, vat_rate_id, duration_minutes, offered_as, usual_capacity, delivery, session_deposit_percent)
values ('$service', '$ws', 'Massage', 6000, '$rate', 60, 'appointment', 1, 'online', 25);
insert into public.session_practitioners (id, workspace_id, display_name) values ('$teacher', '$ws', 'Ana');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values ('$ws', '$teacher', '$service');
insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, on_date, starts, ends, available)
values ('$ws', '$teacher', extract(isodow from (now() at time zone 'Europe/Paris')::date + 3)::int, null, '09:00', '13:00', true);
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, price_minor, currency)
values ('$product', '$ws', 'session_pass', 'Five classes', 5, 60, 6000, 'EUR');
SQL
by() { q "begin; $(as "$1") $2 commit;" | tail -1; }
sell() { by "$owner" "select 'x' from public.session_entitlement_sell_v1('$ws', '$(uid)', '$person', '$product', 'settled', null);" >/dev/null; }
# the unpaid invoices of the person in one collective invoice: its id
gather() {
  local ids
  ids=$(q "select string_agg(id::text, ',') from public.invoices where workspace_id = '$ws' and settled_by_invoice_id is null and kind <> 'settlement' and total_cents > 0")
  by "$owner" "select public.settle_invoices('$ws', '$person', '{$ids}'::uuid[]);"
}
# money of the person came in: the id of its entry
money() { q "insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period, allocation_mode)
  values ('$ws', '$person', 'credit', 'payment', $1, 'Transfer', to_char(now(), 'YYYY-MM'), 'explicit') returning id" | head -1; }
match() { echo "select public.match_invoice('$1', '$2', '$3', 'race', $4);"; }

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
# race NAME HOLDER CONTENDER: the owner runs the holder and keeps the transaction open; the contender must be seen waiting on a lock
race() {
  local name=$1 a b
  rm -f "$scratch/ready"
  psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/$name.a" 2>&1 <<SQL &
begin;
$(as "$owner")
$2
reset role;
\! touch '$scratch/ready'
select pg_sleep(3);
commit;
SQL
  a=$!
  wait_marker "$scratch/ready" || { cat "$scratch/$name.a" >&2; exit 1; }
  PGAPPNAME="collective-race-$name" psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/$name.b" 2>&1 <<SQL &
begin;
$3
commit;
SQL
  b=$!
  wait_lock "collective-race-$name" || { cat "$scratch/$name.b" >&2; exit 1; }
  wait "$a" || { echo "::error::the holder of $name failed" >&2; cat "$scratch/$name.a" >&2; exit 1; }
  wait "$b" || { echo "::error::the contender of $name failed" >&2; cat "$scratch/$name.b" >&2; exit 1; }
}

# (L) an appointment and a pass, 75.00 together, paid while the hold of the appointment ends
by "$login" "select 'x' from public.book_appointment_once('$ws', '$(uid)', '$service', '$teacher',
  ((now() at time zone 'Europe/Paris')::date + 3 + time '10:00') at time zone 'Europe/Paris', '$person');" >/dev/null
sell
all=$(gather)
deposit=$(q "select id from public.session_deposits where workspace_id = '$ws'")
q "update public.session_deposits set hold_until = now() - interval '1 minute' where id = '$deposit'" >/dev/null
race lapse "$(match "$all" "$(money 7500)" exact 7500)" "select public.session_deposit_lapse('$deposit');"
expect "the end of the hold finds it paid" "$(tail -1 "$scratch/lapse.b")" "f"
expect "the appointment is confirmed" "$(q "select d.state || ' ' || b.state from public.session_deposits d join public.session_bookings b on b.id = d.booking_id where d.id = '$deposit'")" "paid booked"
expect "nothing was credited" "$(q "select count(*) from public.invoices where workspace_id = '$ws' and total_cents < 0")" "0"
echo "lapse: the end of the hold waited for the payment and left the appointment"

# (T) two passes in one collective invoice of 120.00, paid by two halves at once
sell; sell
all=$(gather)
race halves "$(match "$all" "$(money 6000)" under_accepted 6000)" "$(as "$owner") $(match "$all" "$(money 6000)" exact 6000)"
expect "both halves are there" "$(q "select paid_cents from public.invoice_matches where invoice_id = '$all'")" "12000"
expect "both passes are valid" "$(q "select string_agg(e.state, ' ') from public.session_entitlements e join public.invoices i on i.id = e.source_invoice_id where i.settled_by_invoice_id = '$all'")" "active active"
echo "halves: the second payment waited and completed the collective invoice"
