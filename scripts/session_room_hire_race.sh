#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# The hire of rooms invoiced by many processes at once. pgTAP 954 runs in one transaction and cannot show it; here each
# request is its own psql process on CI's disposable database.
#   (B) last month closed twenty times at once, half by the owner and half by the job: one invoice per customer with one
#       line per reservation, and no reservation on two;
#   (I) one reservation invoiced by twenty requests of their own at once: one invoice, which every process is told;
#   (L) one reservation cancelled too late by twenty requests while the job runs: its share is owed once.
# Nobody may fail but the cancellations that come second in (L): a deadlock or any other error fails the script.
# Fresh ids per run; the database is disposable, so nothing is cleaned up.
set -euo pipefail
url=${1:?usage: session_room_hire_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
ws=$(uid); service=$(uid); room=$(uid); line=$(uid)
n=20 people=4 each=5
scratch=$(mktemp -d)
cleanup() {
  local original_status=$?
  rm -rf "$scratch"
  exit "$original_status"
}
trap cleanup EXIT
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
users=(); members=(); teachers=()
for ((i = 0; i < people; i++)); do users+=("$(uid)"); members+=("$(uid)"); teachers+=("$(uid)"); done

{
  for ((i = 0; i < people; i++)); do
    echo "insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
      values ('${users[i]}', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '${users[i]}@hire-race.test', '', now(), now(), now());
      update public.profiles set display_name = 'Person $i', street = '1 rue X', postal_code = '75001', city = 'Paris', country_code = 'FR'
       where id = '${users[i]}';"
  done
  echo "insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                                      vat_regime, vat_id, legal_id, street, city, postal_code, address)
    values ('$ws', 'Hire race', 'FR', 'EUR', 'Europe/Paris', '${users[0]}',
            '{\"invoicing\": true, \"standaloneInvoicing\": true, \"billingCustomers\": true, \"services\": true, \"sessions\": true,
              \"sessionRoomReservations\": true, \"sessionRoomHire\": true}', '{\"member\": [\"makeReservations\", \"reserveRooms\"]}',
            'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120', '4 avenue de Castelnau, 34120 Pézenas');
    -- its first invoice waits for no answer about VAT
    update public.workspaces set vat_regime_confirmed_at = now() where id = '$ws';
    insert into public.vat_rates (workspace_id, label, percent, category, is_default, active, valid_from)
    select '$ws', 'Normal 20 %', 20, 'S', true, true, '2000-01-01'
     where not exists (select 1 from public.vat_rates where workspace_id = '$ws' and is_default);
    insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery, supply_class)
    values ('$service', '$ws', 'Room hire', 0, 60, 'class', 1, 'on_site', 'general');
    insert into public.session_rooms (id, workspace_id, name, kind, capacity) values ('$room', '$ws', 'Treatment room', 'treatment', 6);
    insert into public.price_rule_lines (id, workspace_id, session_room_id, unit, price_minor, currency) values ('$line', '$ws', '$room', 'hour', 1800, 'EUR');"
  for ((i = 0; i < people; i++)); do
    echo "insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
        values ('${members[i]}', '$ws', '${users[i]}', $([[ $i == 0 ]] && echo true || echo false), false, 'active', '2026-01-01');
      insert into public.session_practitioners (id, workspace_id, display_name, member_id) values ('${teachers[i]}', '$ws', 'T$i', '${members[i]}');
      insert into public.session_practitioner_billing_customers (workspace_id, practitioner_id, member_id, linked_by_member_id)
        values ('$ws', '${teachers[i]}', '${members[i]}', '${members[0]}');"
  done
} | psql "$url" -X -q -v ON_ERROR_STOP=1

# writes a reservation of two hours starting at SQL time START with the price it was told, as if it had been made in time
hired() { # INDEX START
  local id; id=$(uid)
  q "insert into public.session_room_reservations (id, workspace_id, room_id, practitioner_id, purpose, starts_at, ends_at, occupied, reserved_by)
       values ('$id', '$ws', '$room', '${teachers[$1]}', 'own_work', $2, $2 + interval '2 hours', tstzrange($2, $2 + interval '2 hours'), '${members[$1]}');
     insert into public.session_room_hires (workspace_id, reservation_id, practitioner_id, holder_member_id, customer_member_id, room_id, starts_at,
         ends_at, price_line_id, owner_kind, unit, mode, units, unit_price_minor, amount_minor, currency, service_id, cancel_until, late_share_percent)
       values ('$ws', '$id', '${teachers[$1]}', '${members[$1]}', '${members[$1]}', '$room', $2, $2 + interval '2 hours', '$line',
         'session_room', 'hour', 'per_unit', 2, 1800, 3600, 'EUR', '$service', $2 - interval '24 hours', 50);" >/dev/null
  echo "$id"
}
as() { # INDEX STATEMENT
  echo "select set_config('request.jwt.claims', '{\"sub\":\"${users[$1]}\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', true);
    set local role authenticated; $2"
}
close="select public.session_room_hire_bill_due('$ws');"
# all NAME: runs the statements in $scratch/NAME.*.sql at once, each its own transaction starting at the same second;
# leaves how many went through in $won, and fails when one was refused by another code than CODE
all() { # NAME [CODE]
  local name=$1 file start pids=() status
  start=$(q "select extract(epoch from clock_timestamp() + interval '3 seconds')")
  won=0
  for file in "$scratch/$name".*.sql; do
    { echo "begin; select pg_sleep(greatest(0, $start - extract(epoch from clock_timestamp())));"; cat "$file"; echo "commit;"; } \
      | psql "$url" -X -qAt -v ON_ERROR_STOP=1 -v VERBOSITY=verbose >"$file.out" 2>&1 &
    pids+=($!)
  done
  for pid in "${pids[@]}"; do
    status=0; wait "$pid" || status=$?
    if [[ "$status" == 0 ]]; then won=$((won + 1)); fi
  done
  if grep -hE 'ERROR:  [A-Z0-9]{5}' "$scratch/$name".*.out | grep -vE "ERROR:  (${2:-none}):"; then
    echo "::error::$name: a process failed for another reason" >&2; exit 1
  fi
}

# (B) last month, closed by twenty
for ((i = 0; i < people; i++)); do
  for ((k = 0; k < each; k++)); do
    hired "$i" "(date_trunc('month', now()) - interval '20 days' + interval '$((i * each + k)) days' * 0.5)" >/dev/null
  done
done
for ((i = 0; i < n; i++)); do
  if ((i % 2)); then echo "$close"; else as 0 "$close"; fi >"$scratch/close.$i.sql"
done
all close
expect "every closing goes through" "$won" "$n"
expect "every reservation is owed once and invoiced" "$(q "select count(*) || ' ' || count(distinct reservation_id) || ' ' || count(invoice_id)
  from public.session_room_hire_charges where workspace_id = '$ws'")" "20 20 20"
expect "one invoice for each customer" "$(q "select count(*) || ' ' || count(distinct member_id) from public.invoices where workspace_id = '$ws'")" "4 4"
expect "one line for each reservation" "$(q "select string_agg(distinct jsonb_array_length(lines) || ' ' || total_cents, ',') from public.invoices where workspace_id = '$ws'")" "5 18000"
echo "close: twenty closings of one month made one invoice per customer"

# (I) one reservation, invoiced by twenty
one=$(hired 1 "(now() - interval '3 hours')")
for ((i = 0; i < n; i++)); do as 0 "select public.session_room_hire_invoice_v1('$ws', '$one', '$(uid)')::text;" >"$scratch/one.$i.sql"; done
all one
expect "every request is answered" "$won" "$n"
expect "one invoice more" "$(q "select count(*) from public.invoices where workspace_id = '$ws'")" "5"
expect "every process is told that invoice" "$(cat "$scratch"/one.*.out | grep -oE '"invoice_id": "[^"]+"' | sort -u | wc -l | tr -d ' ')" "1"
echo "one: twenty requests for one reservation made one invoice"

# (L) one reservation cancelled too late by twenty, while the job runs
late=$(hired 2 "(now() + interval '3 hours')")
for ((i = 0; i < n; i++)); do
  if ((i % 4 == 3)); then echo "$close"; else as 2 "select public.cancel_session_room_reservation_v1('$ws', '$(uid)', '$late')::text;"; fi >"$scratch/late.$i.sql"
done
all late DKO17
expect "the five runs of the job and one cancellation go through" "$won" "6"
expect "its share is owed once" "$(q "select string_agg(kind || ' ' || amount_minor, ',') from public.session_room_hire_charges where reservation_id = '$late'")" "late_cancellation 1800"
echo "late: fifteen cancellations of one reservation owe its share once"
