#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Nobody leads two classes at one time while two people plan at the same moment. pgTAP 978 runs in one transaction and cannot
# show it; here each side is its own psql process on CI's disposable database. The exclusion constraint of the sessions knows
# the lead alone, so a lock per person decides.
#   (L) Ben gets a session of his own while the timetable is saved with him as a co-teacher at that time. The save WAITS, then
#       is refused: he is taken;
#   (T) the timetable is saved with Ben as a co-teacher while he gets a session of his own. The session WAITS, then is refused;
#   (C) Ben joins two sessions of the same hour as a co-teacher. The second WAITS, then is refused;
#   (O) the same two people are placed in two classes of different hours, named the other way round. The second WAITS and goes
#       through: they are taken in one order, so neither waits for the other.
# A holder that never took its lock, or a contender that never waited, fails the script: nothing here can pass empty.
# Fresh ids per run; the database is disposable, so nothing is cleaned up.
set -euo pipefail
url=${1:?usage: session_leaders_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
ws=$(uid); owner=$(uid); service=$(uid); anna=$(uid); ben=$(uid); cara=$(uid)
first=$(uid); other=$(uid); late=$(uid); later=$(uid); one=$(uid); two=$(uid)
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
values ('$owner', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$owner@leaders-race.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
values ('$ws', 'Leaders race', 'FR', 'EUR', 'Europe/Paris', '$owner', '{"services": true, "sessions": true}');
insert into public.members (workspace_id, user_id, is_owner, is_admin, status) values ('$ws', '$owner', true, true, 'active');
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery)
values ('$service', '$ws', 'Workshop', 0, 60, 'class', 10, 'online');
insert into public.session_practitioners (id, workspace_id, display_name)
values ('$anna', '$ws', 'Anna'), ('$ben', '$ws', 'Ben'), ('$cara', '$ws', 'Cara');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
values ('$ws', '$anna', '$service'), ('$ws', '$ben', '$service'), ('$ws', '$cara', '$service');
SQL
day=$(q "select (now() at time zone 'Europe/Paris')::date + 7")

# session ID LEAD HOUR: a class of one hour on that day, written by the server
session() {
  echo "insert into public.sessions (id, workspace_id, service_id, practitioner_id, starts_at, ends_at, capacity, origin, state)
        select '$1', '$ws', '$service', '$2', at, at + interval '1 hour', 10, 'single', 'scheduled'
          from (select (date '$day' + time '$3') at time zone 'Europe/Paris' as at) t;"
}
# teachers ID...: them as the list of leaders the commands take
teachers() {
  local list="" id
  for id in "$@"; do list+="${list:+, }{\"practitioner_id\": \"$id\", \"role\": \"teacher\"}"; done
  echo "[$list]"
}
# save HOUR TEACHER...: the owner plans one date at that hour with those teachers
save() {
  local hour=$1; shift
  echo "$(as "$owner") select public.session_entry_save('$ws', null, null, jsonb_build_object('service_id', '$service',
    'weekday', extract(isodow from date '$day'), 'starts_local', '$hour', 'valid_from', '$day', 'valid_until', '$day',
    'leaders', '$(teachers "$@")'::jsonb))::text;"
}
# led SESSION TEACHER...: the server gives a session those teachers
led() {
  local id=$1; shift
  echo "select public.session_leaders_write('$id', '$(teachers "$@")');"
}
# places HOUR: how many classes of that hour Ben is in
places() {
  q "select count(*) from public.session_leaders l join public.sessions s on s.id = l.session_id
      where s.workspace_id = '$ws' and l.practitioner_id = '$ben' and s.starts_at = (date '$day' + time '$1') at time zone 'Europe/Paris'"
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
  PGAPPNAME="leaders-race-$name" psql "$url" -X -qAt -v ON_ERROR_STOP=1 -v VERBOSITY=verbose >"$scratch/$name.b" 2>&1 <<SQL &
begin;
$3
commit;
SQL
  contender=$!
  wait_lock "leaders-race-$name" || { cat "$scratch/$name.b" >&2; exit 1; }
  touch "$scratch/go"
  wait "$holder" || { echo "::error::$name: the first failed" >&2; cat "$scratch/$name.a" >&2; exit 1; }
  if wait "$contender"; then
    [[ "$4" == through ]] || { echo "::error::$name: the second went through" >&2; exit 1; }
  elif [[ "$4" != refused ]] || ! grep -q 'DKO02' "$scratch/$name.b"; then
    echo "::error::$name: the second did not end as $4" >&2; cat "$scratch/$name.b" >&2; exit 1
  fi
}

race lead "$(session "$first" "$ben" 09:00)" "$(save 09:00 "$anna" "$ben")" refused
expect "Ben gives his session alone" "$(places 09:00)" "1"
echo "lead first: the timetable waited and was refused"

race timetable "$(save 11:00 "$anna" "$ben")" "$(session "$other" "$ben" 11:00)" refused
expect "Ben is in the class of the timetable alone" "$(places 11:00)" "1"
echo "timetable first: the session waited and was refused"

q "$(session "$late" "$anna" 14:00) $(session "$later" "$cara" 14:00)" >/dev/null
race both "$(led "$late" "$anna" "$ben")" "$(led "$later" "$cara" "$ben")" refused
expect "Ben joined one of the two" "$(places 14:00)" "1"
echo "two co-teachers: the second waited and was refused"

q "$(session "$one" "$anna" 16:00) $(session "$two" "$ben" 18:00)" >/dev/null
race order "$(led "$one" "$anna" "$ben")" "$(led "$two" "$ben" "$anna")" through
expect "Ben is in both classes" "$(places 16:00) $(places 18:00)" "1 1"
echo "named the other way round: the second waited and went through"
