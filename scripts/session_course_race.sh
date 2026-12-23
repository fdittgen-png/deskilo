#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# A course booked whole while somebody else books it, or while its timetable entry is saved. pgTAP 974 runs in one
# transaction and cannot show it; here each side is its own psql process on CI's disposable database.
#   (S) a person is booking the course and waits for its last evening; the operator saves the entry with a new price. The
#       save WAITS on the evenings, then both go through: the enrolment has the price it was booked at, the course the new one;
#   (L) two people book the last place of every evening. The second WAITS, then is refused as full and has nothing.
# A holder that never took its lock, or a contender that never waited, fails the script: nothing here can pass empty.
# Fresh ids per run; the database is disposable, so nothing is cleaned up.
set -euo pipefail
url=${1:?usage: session_course_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
ws=$(uid); owner=$(uid); one=$(uid); two=$(uid); three=$(uid); service=$(uid); room=$(uid); teacher=$(uid)
scratch=$(mktemp -d)
cleanup() {
  local original_status=$?
  touch "$scratch/go"
  rm -rf "$scratch"
  exit "$original_status"
}
trap cleanup EXIT
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
as_owner="select set_config('request.jwt.claims', '{\"sub\":\"$owner\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', true); set local role authenticated;"
psql "$url" -X -q -v ON_ERROR_STOP=1 <<SQL
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select id::uuid, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', id || '@course-race.test', '', now(), now(), now()
  from (values ('$owner'), ('$two'), ('$three')) v(id);
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
values ('$ws', 'Course race', 'FR', 'EUR', 'Europe/Paris', '$owner', '{"services": true, "sessions": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values ('$one', '$ws', '$owner', true, true, 'active', '2026-01-01'), ('$two', '$ws', '$two', false, false, 'active', '2026-01-01'),
       ('$three', '$ws', '$three', false, false, 'active', '2026-01-01');
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery)
values ('$service', '$ws', 'Yoga course', 12000, 60, 'course', 2, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values ('$room', '$ws', 'Studio', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values ('$teacher', '$ws', 'Ana');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values ('$ws', '$teacher', '$service');
SQL
# four evenings with two places each, from the day after tomorrow, at the price given
entry_json() {
  echo "(select jsonb_build_object('service_id', '$service', 'practitioner_id', '$teacher', 'room_id', '$room', 'weekday', extract(isodow from day)::int,
    'starts_local', '18:00', 'capacity', 2, 'valid_from', day, 'course', jsonb_build_object('title', 'Beginners', 'occurrences', 4, 'price_minor', $1))
    from (select (now() at time zone 'Europe/Paris')::date + 2 as day) d)"
}
saved=$(q "begin; $as_owner select public.session_entry_save('$ws', null, null, $(entry_json 9000))::text; commit;" | grep '^{.*entry_id' | tail -1)
entry=$(q "select '$saved'::jsonb ->> 'entry_id'")
[[ "$entry" =~ ^[0-9a-f-]{36}$ ]] || { echo "::error::fixture incomplete: '$saved'" >&2; exit 1; }
rev=$(q "select revision from public.session_timetable_entries where id = '$entry'")
course=$(q "select course_series_id from public.session_timetable_entries where id = '$entry'")
last=$(q "select id from public.sessions where course_series_id = '$course' order by starts_at desc limit 1")
expect "the course has its four evenings" "$(q "select count(*) from public.sessions where course_series_id = '$course' and state = 'scheduled'")" "4"
book() { echo "select public.session_course_book_v1('$ws', '$(uid)', '$course', '$1')::text;"; }
enrolled() { q "select coalesce((select e.price_minor || ' ' || e.currency || ' ' || (select count(*) from public.session_bookings b where b.enrolment_id = e.id and b.state = 'booked') from public.session_enrolments e where e.course_series_id = '$course' and e.member_id = '$1'), 'none')"; }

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
# hold NAME STATEMENT: runs it and keeps the transaction open until $scratch/go is there, twenty seconds at most
hold() {
  rm -f "$scratch/ready" "$scratch/go"
  psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/$1.log" 2>&1 <<SQL &
begin;
$2
\! touch '$scratch/ready'
\! i=0; while [ ! -e '$scratch/go' ] && [ \$i -lt 200 ]; do sleep 0.1; i=\$((i+1)); done
commit;
SQL
}
# contend NAME STATEMENT: runs it as the owner, in the background, under a name wait_lock can find
contend() {
  PGAPPNAME="course-race-$1" psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/$1.log" 2>&1 <<SQL &
begin;
$as_owner
$2
commit;
SQL
}
# done_ok NAME PID: that process went through
done_ok() { wait "$2" || { echo "::error::$1 failed" >&2; cat "$scratch/$1.log" >&2; exit 1; }; }

# (S) a booking that holds the first evenings, and the entry saved with a new price
hold evening "select 1 from public.sessions where id = '$last' for update;"; h=$!
wait_marker "$scratch/ready" || { cat "$scratch/evening.log" >&2; exit 1; }
contend booking "$(book "$one")"; b=$!
wait_lock course-race-booking || { cat "$scratch/booking.log" >&2; exit 1; }
contend saving "select public.session_entry_save('$ws', '$entry', $rev, $(entry_json 9500))::text;"; s=$!
wait_lock course-race-saving || { cat "$scratch/saving.log" >&2; exit 1; }
touch "$scratch/go"
done_ok evening "$h"; done_ok booking "$b"; done_ok saving "$s"
expect "the course is booked whole at the price it had" "$(enrolled "$one")" "9000 EUR 4"
expect "the course has its new price" "$(q "select price_minor from public.session_course_series where id = '$course'")" "9500"
echo "saving: the entry waited for the booking, and both went through"

# (L) two people for the last place
hold first "$as_owner $(book "$two")"; h=$!
wait_marker "$scratch/ready" || { cat "$scratch/first.log" >&2; exit 1; }
contend second "$(book "$three")"; b=$!
wait_lock course-race-second || { cat "$scratch/second.log" >&2; exit 1; }
touch "$scratch/go"
done_ok first "$h"
wait "$b" && { echo "::error::the second booking of the last place went through" >&2; exit 1; }
grep -q 'is full' "$scratch/second.log" || { echo "::error::the second booking was not refused as full" >&2; cat "$scratch/second.log" >&2; exit 1; }
expect "the first has the course" "$(enrolled "$two")" "9500 EUR 4"
expect "the second has nothing of it" "$(enrolled "$three")" "none"
expect "nobody holds a place beside the two" "$(q "select count(*) from public.session_bookings b join public.sessions s on s.id = b.session_id where s.course_series_id = '$course' and b.state <> 'cancelled'")" "8"
echo "last place: the second booking waited, then was refused whole"
