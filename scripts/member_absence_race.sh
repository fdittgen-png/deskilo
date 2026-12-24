#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Nobody is given a class for a time at which their absence is approved at that very moment. pgTAP 980 runs in one transaction
# and cannot show it; here each side is its own psql process on CI's disposable database. Both take the timetable's lock.
#   (A) Ben is put onto a class while the owner approves his day off. The approval WAITS, then is refused, naming the class;
#       approved again, with the class known, it goes through, and the class stays;
#   (B) the owner approves Ben's day off while he is put onto a class of that day. The class WAITS, then is refused: he is away.
# A holder that never took its lock, or a contender that never waited, fails the script: nothing here can pass empty.
# Fresh ids per run; the database is disposable, so nothing is cleaned up.
set -euo pipefail
url=${1:?usage: member_absence_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
ws=$(uid); owner=$(uid); person=$(uid); service=$(uid); anna=$(uid); ben=$(uid)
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
select x, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', x || '@absence-race.test', '', now(), now(), now()
  from unnest(array['$owner', '$person']::uuid[]) x;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
values ('$ws', 'Absence race', 'FR', 'EUR', 'Europe/Paris', '$owner', '{"services": true, "sessions": true, "memberAbsences": true}');
insert into public.members (workspace_id, user_id, is_owner, is_admin, status)
values ('$ws', '$owner', true, true, 'active'), ('$ws', '$person', false, false, 'active');
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery)
values ('$service', '$ws', 'Workshop', 0, 60, 'class', 10, 'online');
insert into public.session_practitioners (id, workspace_id, display_name, member_id)
values ('$anna', '$ws', 'Anna', null),
       ('$ben', '$ws', 'Ben', (select id from public.members where workspace_id = '$ws' and user_id = '$person'));
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
values ('$ws', '$anna', '$service'), ('$ws', '$ben', '$service');
SQL
day=$(q "select (now() at time zone 'Europe/Paris')::date + 7")
next=$(q "select date '$day' + 1")

# class DAY: the owner plans one class of Anna's on that day; prints its timetable entry
class() {
  q "begin; $(as "$owner") select public.session_entry_save('$ws', null, null, jsonb_build_object('service_id', '$service',
    'weekday', extract(isodow from date '$1'), 'starts_local', '10:00', 'valid_from', '$1', 'valid_until', '$1',
    'practitioner_id', '$anna'))::text; commit;" >/dev/null
  q "select id from public.session_timetable_entries where workspace_id = '$ws' and valid_from = '$1'"
}
# asked DAY: Ben asks for that day off; prints the request
asked() {
  q "begin; $(as "$person") select public.absence_request_v1('$ws', gen_random_uuid(), 'leave', '$1', '$1')::text; commit;" >/dev/null
  q "select e.id from public.events e where e.workspace_id = '$ws' and e.type = 'member_absence' and e.payload ->> 'first_day' = '$1'"
}
# yes REQUEST: the owner approves it
yes() { echo "$(as "$owner") select public.respond_to_event('$1', true)::text;"; }
# staff ENTRY DAY: the owner puts Ben onto the class of that day
staff() {
  echo "$(as "$owner") select public.session_exception_save('$ws', '$1',
    (select revision from public.session_timetable_entries where id = '$1'), '$2',
    jsonb_build_object('kind', 'restaffed', 'practitioner_id', '$ben'))::text;"
}
# state DAY: the absence of that day and who gives its class
state() {
  q "select a.state || ' ' || p.display_name from public.member_absences a
       join public.sessions s on s.workspace_id = a.workspace_id and s.recurrence_date = a.first_day
       join public.session_practitioners p on p.id = s.practitioner_id
      where a.workspace_id = '$ws' and a.first_day = '$1'"
}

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
# WANT is what becomes of the second: refused, as someone is taken, or through.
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
  PGAPPNAME="absence-race-$name" psql "$url" -X -qAt -v ON_ERROR_STOP=1 -v VERBOSITY=verbose >"$scratch/$name.b" 2>&1 <<SQL &
begin;
$3
commit;
SQL
  contender=$!
  wait_lock "absence-race-$name" || { cat "$scratch/$name.b" >&2; exit 1; }
  touch "$scratch/go"
  wait "$holder" || { echo "::error::$name: the first failed" >&2; cat "$scratch/$name.a" >&2; exit 1; }
  if wait "$contender"; then
    [[ "$4" == through ]] || { echo "::error::$name: the second went through" >&2; exit 1; }
  elif [[ "$4" != refused ]] || ! grep -q 'DKO02' "$scratch/$name.b"; then
    echo "::error::$name: the second did not end as $4" >&2; cat "$scratch/$name.b" >&2; exit 1
  fi
}

one=$(class "$day"); two=$(class "$next")
first=$(asked "$day"); second=$(asked "$next")

race assigned "$(staff "$one" "$day")" "$(yes "$first")" refused
grep -q class_assigned "$scratch/assigned.b" || { echo "::error::the approval did not name the class" >&2; exit 1; }
expect "Ben gives the class, his day off still waits" "$(state "$day")" "requested Ben"
q "begin; $(yes "$first") commit;" >/dev/null
expect "approved with the class known, the class stays" "$(state "$day")" "approved Ben"
echo "class first: the approval waited and was refused, then went through"

race approved "$(yes "$second")" "$(staff "$two" "$next")" refused
grep -q practitioner_away "$scratch/approved.b" || { echo "::error::the class was not refused as he is away" >&2; exit 1; }
expect "Ben has his day off, Anna the class" "$(state "$next")" "approved Anna"
echo "approval first: the class waited and was refused"
