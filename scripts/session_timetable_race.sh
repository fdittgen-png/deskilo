#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# #3631 (studio S2) -- the timetable's generator and an operator's edit of the same entry at once. pgTAP 674 runs in one
# transaction and cannot show it; here each side is its own psql process on CI's disposable database.
#   (E) the hourly run is making an entry's sessions and keeps its transaction open; the operator saves a new time for
#       that entry from the revision read. The save WAITS on the entry's lock, then applies: every session of the entry
#       is of the new revision and at the new time, one per occurrence, none left over from the old one;
#   (G) two runs make the same entry's sessions at once: the second WAITS, then makes nothing: one row per occurrence;
#   (S) two operators save the same entry from the same revision: the second WAITS, then is refused DKO05 naming the
#       revision the first one wrote.
# A holder that never took its lock, or a contender that never waited, fails the script: nothing here can pass empty.
# Fresh ids per run; the database is disposable, so nothing is cleaned up.
set -euo pipefail
url=${1:?usage: session_timetable_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
ws=$(uid); owner=$(uid); service=$(uid); room=$(uid); teacher=$(uid)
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
values ('$owner', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$owner@timetable-race.test', '',
        now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
values ('$ws', 'Timetable race', 'FR', 'EUR', 'Europe/Paris', '$owner', '{"services": true, "sessions": true}');
insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
values ('$ws', '$owner', true, true, 'active', '2026-01-01');
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery)
values ('$service', '$ws', 'Yoga', 1500, 60, 'class', 12, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values ('$room', '$ws', 'Studio', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values ('$teacher', '$ws', 'Ana');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values ('$ws', '$teacher', '$service');
SQL
# one weekday from tomorrow on, so the window ahead holds an occurrence each week
entry_json() {
  echo "jsonb_build_object('service_id', '$service', 'practitioner_id', '$teacher', 'room_id', '$room', 'weekday', $2,
    'starts_local', '$1', 'capacity', 12, 'valid_from', (now() at time zone 'Europe/Paris')::date)"
}
weekday=$(q "select extract(isodow from (now() at time zone 'Europe/Paris')::date + 1)::int")
saved=$(q "$as_owner select public.session_entry_save('$ws', null, null, $(entry_json 10:00 "$weekday"))::text" | tail -1)
entry=$(q "select '$saved'::jsonb ->> 'entry_id'")
[[ "$entry" =~ ^[0-9a-f-]{36}$ ]] || { echo "::error::fixture incomplete: '$saved'" >&2; exit 1; }
rev=$(q "select revision from public.session_timetable_entries where id = '$entry'")
# the hourly run is the server's (session_generate is executed by the scheduled job, never by a signed-in person)
as_server="reset role; select set_config('request.jwt.claims', '', true);"
occurrences() { q "select count(*) || '/' || count(distinct (recurrence_date, occurrence_index)) from public.sessions where entry_id = '$entry' and state = 'scheduled'"; }
first=$(occurrences)
[[ "${first%%/*}" -ge 2 && "${first%%/*}" == "${first##*/}" ]] || { echo "::error::the first save made '$first'" >&2; exit 1; }
echo "fixture: entry $entry at revision $rev made $first sessions"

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
# race NAME HOLDER CONTENDER: the holder runs its statement and keeps its transaction open; the contender runs its own
# and must be seen waiting on a lock. Their output is in $scratch/NAME.a and $scratch/NAME.b; the contender's exit is
# in $scratch/NAME.exit.
race() {
  local name=$1 a b
  rm -f "$scratch/ready"
  psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/$name.a" 2>&1 <<SQL &
begin;
$as_owner
$2
reset role;
\! touch '$scratch/ready'
select pg_sleep(4);
commit;
SQL
  a=$!
  wait_marker "$scratch/ready" || { cat "$scratch/$name.a" >&2; exit 1; }
  PGAPPNAME="timetable-race-$name" psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/$name.b" 2>&1 <<SQL &
begin;
$as_owner
$3
commit;
SQL
  b=$!
  wait_lock "timetable-race-$name" || { cat "$scratch/$name.b" >&2; exit 1; }
  wait "$a" || { echo "::error::the holder of $name failed" >&2; cat "$scratch/$name.a" >&2; exit 1; }
  local status=0
  wait "$b" || status=$?
  echo "$status" >"$scratch/$name.exit"
}

# (E) the hourly run and an operator's edit
race edit "$as_server select public.session_generate('$entry', public.session_horizon('$ws'))::text;" \
  "select public.session_entry_save('$ws', '$entry', $rev, $(entry_json 11:00 "$weekday"))::text;"
[[ "$(cat "$scratch/edit.exit")" == 0 ]] || { echo "::error::the operator's save after the run was refused" >&2; cat "$scratch/edit.b" >&2; exit 1; }
rev2=$(q "select revision from public.session_timetable_entries where id = '$entry'")
expect "the save raised the revision once" "$rev2" "$((rev + 1))"
expect "every scheduled session is of the saved revision, at the saved time" \
  "$(q "select count(*) filter (where entry_revision <> $rev2 or (starts_at at time zone 'Europe/Paris')::time <> '11:00') from public.sessions where entry_id = '$entry' and state = 'scheduled'")" "0"
after=$(occurrences)
expect "one session per occurrence after the edit" "${after%%/*}" "${after##*/}"
expect "the edit kept every occurrence" "${after%%/*}" "${first%%/*}"
echo "edit: the operator's save waited for the run, then applied revision $rev2 to $after sessions"

# (G) two runs of the same entry
race twice "$as_server select public.session_generate('$entry', public.session_horizon('$ws'))::text;" \
  "$as_server select public.session_generate('$entry', public.session_horizon('$ws')) ->> 'made';"
[[ "$(cat "$scratch/twice.exit")" == 0 ]] || { echo "::error::the second run failed" >&2; cat "$scratch/twice.b" >&2; exit 1; }
expect "the second run made nothing" "$(grep -E '^[0-9]+$' "$scratch/twice.b" | tail -1)" "0"
expect "still one session per occurrence" "$(occurrences)" "$after"
echo "twice: the second run waited, then made nothing"

# (S) two operators from the same revision
race stale "select public.session_entry_save('$ws', '$entry', $rev2, $(entry_json 12:00 "$weekday"))::text;" \
  "select public.session_entry_save('$ws', '$entry', $rev2, $(entry_json 13:00 "$weekday"))::text;"
[[ "$(cat "$scratch/stale.exit")" != 0 ]] && grep -q 'DKO05\|changed since it was read' "$scratch/stale.b" || {
  echo "::error::the second save from a stale revision was not refused" >&2; cat "$scratch/stale.b" >&2; exit 1
}
expect "the first operator's time holds" \
  "$(q "select count(*) filter (where (starts_at at time zone 'Europe/Paris')::time <> '12:00') from public.sessions where entry_id = '$entry' and state = 'scheduled'")" "0"
echo "stale: the second save waited, then was refused: $(grep -m1 'ERROR' "$scratch/stale.b")"
