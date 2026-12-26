#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# A new price of a service and a booking, or the timetable, at the same moment. pgTAP 958 runs in one transaction and
# cannot show it; here each side is its own psql process on CI's disposable database.
#   (B) a person is booking a class and keeps the transaction open; the price of its service changes. The change WAITS on
#       the class, then sees the booking: that class keeps the price it was booked at, every other one takes the new price;
#   (P) the price is changing; a person books. The booking WAITS on the class, then holds a place at the new price;
#   (G) the timetable is making the sessions of an entry; the price changes. The change WAITS on the service, then finds
#       the sessions just made and gives them the new price;
#   (M) the price is changing; the timetable makes the sessions of another entry. It WAITS on the service, then makes
#       them at the new price.
# A holder that never took its lock, or a contender that never waited, fails the script: nothing here can pass empty.
# Fresh ids per run; the database is disposable, so nothing is cleaned up.
set -euo pipefail
url=${1:?usage: session_price_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
ws=$(uid); owner=$(uid); person=$(uid); service=$(uid); room=$(uid); teacher=$(uid)
booked=$(uid); raced=$(uid); free=$(uid); entry=$(uid); entry2=$(uid); product=$(uid)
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
values ('$owner', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$owner@price-race.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
values ('$ws', 'Price race', 'FR', 'EUR', 'Europe/Paris', '$owner', '{"invoicing": true, "standaloneInvoicing": true, "invoiceCreditNotes": true, "services": true, "sessions": true, "sessionPasses": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values ('$person', '$ws', '$owner', true, true, 'active', '2026-01-01');
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery)
values ('$service', '$ws', 'Yin yoga', 2000, 60, 'class', 12, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values ('$room', '$ws', 'Studio', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values ('$teacher', '$ws', 'Ana');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values ('$ws', '$teacher', '$service');
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state,
                             offered_price_minor, currency)
select id::uuid, '$ws', '$service', '$teacher', '$room', date_trunc('day', now()) + make_interval(days => 3, hours => h),
       date_trunc('day', now()) + make_interval(days => 3, hours => h + 1), 12, 'single', 'scheduled', 2000, 'EUR'
  from (values ('$booked', 9), ('$raced', 11), ('$free', 13)) v(id, h);
-- two entries of the timetable that have made nothing yet, weekly from the day after those three
insert into public.session_timetable_entries (id, workspace_id, service_id, practitioner_id, room_id, weekday, starts_local,
                                              duration_minutes, capacity, valid_from)
select id::uuid, '$ws', '$service', '$teacher', '$room', extract(isodow from day)::int, at::time, 60, 12, day
  from (values ('$entry', '10:00'), ('$entry2', '15:00')) v(id, at), (select (now() at time zone 'Europe/Paris')::date + 5 as day) d;
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, category_ids, price_minor, currency)
values ('$product', '$ws', 'session_pass', 'Ten classes', 10, 180, '{}', 16000, 'EUR');
insert into public.session_entitlements (workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until, state,
                                         source_kind, granted_by_member_id, grant_reason)
values ('$ws', '$person', '$product', '{"kind": "session_pass", "name": "Ten classes", "sessions": 10, "category_ids": []}', 10,
        current_date - 1, current_date + 60, 'active', 'grant', '$person', 'race');
SQL
book() { echo "select public.book_session_once('$ws', '$(uid)', '$1', '$person')::text;"; }
reprice() { echo "update public.services set price_cents = $1 where id = '$service';"; }
# the sessions are made by the server's scheduled run, never by a signed-in person
generate() { echo "reset role; select set_config('request.jwt.claims', '', true); select public.session_generate('$1', public.session_horizon('$ws'))::text;"; }
price() { q "select offered_price_minor || ' ' || currency from public.sessions where id = '$1'"; }
prices() { q "select string_agg(distinct coalesce(offered_price_minor::text, 'none'), ',') from public.sessions where entry_id = '$1'"; }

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
  PGAPPNAME="price-race-$name" psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/$name.b" 2>&1 <<SQL &
begin;
$as_owner
$3
commit;
SQL
  b=$!
  wait_lock "price-race-$name" || { cat "$scratch/$name.b" >&2; exit 1; }
  wait "$a" || { echo "::error::the holder of $name failed" >&2; cat "$scratch/$name.a" >&2; exit 1; }
  wait "$b" || { echo "::error::the contender of $name failed" >&2; cat "$scratch/$name.b" >&2; exit 1; }
}

# (B) a booking under way, then the price
race booking "$(book "$booked")" "$(reprice 2200)"
expect "the class booked meanwhile keeps its price" "$(price "$booked")" "2000 EUR"
expect "a class nobody booked takes the new one" "$(price "$free")" "2200 EUR"
echo "booking: the new price waited for the booking and left its class at $(price "$booked")"

# (P) the price under way, then a booking
race price "$(reprice 2400)" "$(book "$raced")"
expect "the class booked after the change has the new price" "$(price "$raced")" "2400 EUR"
expect "the class booked before still has its own" "$(price "$booked")" "2000 EUR"
expect "each booking took one class from the pass" "$(q "select sessions_left from public.session_entitlements where member_id = '$person' and unit = 'session'")" "8"
echo "price: the booking waited for the new price and was made at $(price "$raced")"

# (G) the timetable under way, then the price
race making "$(generate "$entry")" "$(reprice 2600)"
expect "the sessions made meanwhile have the new price" "$(prices "$entry")" "2600"
echo "making: the new price waited for the timetable and reached its sessions"

# (M) the price under way, then the timetable
race made "$(reprice 2800)" "$(generate "$entry2")"
expect "the sessions made after the change have the new price" "$(prices "$entry2")" "2800"
echo "made: the timetable waited for the new price and made its sessions at it"
