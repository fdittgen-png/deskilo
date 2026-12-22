#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# One room, one time, many processes. pgTAP 951 and 952 run in one transaction and cannot show it; here each request is
# its own psql process on CI's disposable database.
#   (N) twenty practitioners reserve the same room for the same time at once: one reservation is made, nineteen are
#       refused DKO17 room_taken, and no two rows of the table overlap;
#   (I) one request sent twenty times at once under one id: every process gets the one reservation;
#   (C) nineteen reservations and another practitioner's class want one time of another room at once: one of the twenty
#       holds it, whichever came first, and never a class and a reservation together;
#   (A) the same against an appointment held for its payment;
#   (P) nineteen reservations of a placed room and a member's booking of its office at once: again one of the twenty;
#   (M) ten reservations moved to one time while ten more are asked for it: one holds it, and no move waits for another.
# Every loser must be refused by its own code: a deadlock or any other error fails the script.
# Fresh ids per run; the database is disposable, so nothing is cleaned up.
set -euo pipefail
url=${1:?usage: session_room_reservation_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
ws=$(uid); service=$(uid); room=$(uid); shared=$(uid); held=$(uid); moved=$(uid); placed=$(uid); massage=$(uid); level=$(uid); office=$(uid); healer=$(uid)
n=20
scratch=$(mktemp -d)
cleanup() {
  local original_status=$?
  rm -rf "$scratch"
  exit "$original_status"
}
trap cleanup EXIT
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
users=(); members=(); teachers=()
for ((i = 0; i < n; i++)); do users+=("$(uid)"); members+=("$(uid)"); teachers+=("$(uid)"); done

{
  for ((i = 0; i < n; i++)); do
    echo "insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
      values ('${users[i]}', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '${users[i]}@room-race.test', '', now(), now(), now());"
  done
  echo "insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions)
    values ('$ws', 'Room race', 'FR', 'EUR', 'Europe/Paris', '${users[0]}',
            '{\"services\": true, \"sessions\": true, \"sessionRoomReservations\": true}', '{\"member\": [\"makeReservations\", \"reserveRooms\"]}');
    insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery)
    values ('$service', '$ws', 'Yoga', 1500, 60, 'class', 12, 'on_site'), ('$massage', '$ws', 'Massage', 6000, 60, 'appointment', 1, 'on_site');
    insert into public.levels (id, workspace_id, name) values ('$level', '$ws', 'L');
    insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values ('$office', '$ws', '$level', 'O', 0, 0, 10, 10);
    insert into public.session_rooms (id, workspace_id, name, kind, capacity, place_kind, place_id) values
      ('$room', '$ws', 'Studio', 'yoga', 12, null, null), ('$shared', '$ws', 'Studio 2', 'yoga', 12, null, null),
      ('$held', '$ws', 'Cabin', 'treatment', 1, null, null), ('$moved', '$ws', 'Studio 4', 'yoga', 12, null, null),
      ('$placed', '$ws', 'Studio 3', 'yoga', 12, 'office', '$office');
    insert into public.session_practitioners (id, workspace_id, display_name) values ('$healer', '$ws', 'Healer');
    insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values ('$ws', '$healer', '$massage');"
  for ((i = 0; i < n; i++)); do
    echo "insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
        values ('${members[i]}', '$ws', '${users[i]}', $([[ $i == 0 ]] && echo true || echo false), false, 'active', '2026-01-01');
      insert into public.session_practitioners (id, workspace_id, display_name, member_id) values ('${teachers[i]}', '$ws', 'T$i', '${members[i]}');
      insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
        ('$ws', '${teachers[i]}', '$service'), ('$ws', '${teachers[i]}', '$massage');"
  done
} | psql "$url" -X -q -v ON_ERROR_STOP=1

at() { echo "(date_trunc('day', now()) + interval '3 days $1 hours')"; }
# the statements a process runs, as itself or, for a class or a booking, as the database
reserve() { # INDEX ROOM [REQUEST_ID]
  echo "select set_config('request.jwt.claims', '{\"sub\":\"${users[$1]}\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', true);
    set local role authenticated;
    select public.reserve_session_room_once('$ws', '${3:-$(uid)}', '$2', 'business', $(at 9), $(at 12), '${teachers[$1]}')::text;"
}
class() { # INDEX ROOM
  echo "insert into public.sessions (workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state)
    values ('$ws', '$service', '${teachers[$1]}', '$2', $(at 10), $(at 11), 8, 'single', 'scheduled');"
}
# given by a practitioner of its own: the one of the class may be teaching at that time already
appointment() { # ROOM: held while its deposit is paid
  echo "insert into public.sessions (workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state, hold_until)
    values ('$ws', '$massage', '$healer', '$1', $(at 10), $(at 11), 1, 'appointment', 'held_for_payment', now() + interval '1 day');"
}
# moves the reservation process INDEX already has, onto the time every other process wants
move() { # INDEX RESERVATION
  echo "select set_config('request.jwt.claims', '{\"sub\":\"${users[$1]}\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', true);
    set local role authenticated;
    select public.move_session_room_reservation_v1('$ws', '$(uid)', '$2', $(at 9), $(at 12))::text;"
}
booking() { # INDEX
  echo "insert into public.reservations (workspace_id, member_id, office_id, starts_at, ends_at)
    values ('$ws', '${members[$1]}', '$office', $(at 10), $(at 11));"
}
# all NAME: runs the statements in $scratch/NAME.*.sql at once, each its own transaction starting at the same second,
# and leaves how many went through in $won and every refusal's code in $scratch/NAME.codes
all() {
  local name=$1 file start pids=() status
  start=$(q "select extract(epoch from clock_timestamp() + interval '3 seconds')")
  : >"$scratch/$name.codes"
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
  grep -hoE 'ERROR:  [A-Z0-9]{5}' "$scratch/$name".*.out | awk '{print $2}' | sort | uniq -c >"$scratch/$name.codes" || true
}
# only the codes a loser may meet
only_codes() { # NAME PATTERN
  if awk '{print $2}' "$scratch/$1.codes" | grep -vE "^($2)$"; then
    echo "::error::$1: a loser was refused for another reason" >&2; cat "$scratch/$1".*.out >&2; exit 1
  fi
}

# (N) twenty reservations of one time
for ((i = 0; i < n; i++)); do reserve "$i" "$room" >"$scratch/many.$i.sql"; done
all many
expect "one reservation of twenty is made" "$won" "1"
only_codes many DKO17
expect "nineteen are refused as taken" "$(awk '{s += $1} END {print s + 0}' "$scratch/many.codes")" "19"
expect "each refusal says the room is taken" "$(grep -l '"room_taken"' "$scratch"/many.*.out | wc -l | tr -d ' ')" "19"
expect "no two reservations of a room overlap" "$(q "select count(*) from public.session_room_reservations a
  join public.session_room_reservations b on b.room_id = a.room_id and b.id > a.id and b.starts_at < a.ends_at and a.starts_at < b.ends_at
   and a.state in ('requested', 'reserved') and b.state in ('requested', 'reserved') where a.workspace_id = '$ws'")" "0"
expect "one row is written" "$(q "select count(*) from public.session_room_reservations where room_id = '$room'")" "1"
echo "many: one of twenty reservations made, nineteen refused"

# (I) one request sent twenty times
again=$(uid); request=$(uid)
q "insert into public.session_rooms (id, workspace_id, name, kind, capacity) values ('$again', '$ws', 'Studio 5', 'yoga', 12)" >/dev/null
for ((i = 0; i < n; i++)); do reserve 1 "$again" "$request" >"$scratch/same.$i.sql"; done
all same
expect "every process gets the reservation" "$won" "$n"
expect "nineteen are told it was made before" "$(grep -l '"replayed": true' "$scratch"/same.*.out | wc -l | tr -d ' ')" "19"
expect "one row is written for one request" "$(q "select count(*) from public.session_room_reservations where room_id = '$again'")" "1"
echo "same: one request sent twenty times made one reservation"

# (C) reservations against a class
for ((i = 1; i < n; i++)); do reserve "$i" "$shared" >"$scratch/class.$i.sql"; done
class 0 "$shared" >"$scratch/class.0.sql"
all class
expect "one of nineteen reservations and a class holds the room" "$won" "1"
only_codes class 'DKO17|DKO15'
expect "never both" "$(q "select (select count(*) from public.session_room_reservations where room_id = '$shared')
  + (select count(*) from public.sessions where room_id = '$shared')")" "1"
echo "class: one of twenty holds the room: $(tr -s ' \n' ' ' <"$scratch/class.codes")"

# (A) reservations against an appointment held for its payment
for ((i = 1; i < n; i++)); do reserve "$i" "$held" >"$scratch/held.$i.sql"; done
appointment "$held" >"$scratch/held.0.sql"
all held
expect "one of nineteen reservations and an appointment holds the room" "$won" "1"
only_codes held 'DKO17|DKO15'
expect "never both" "$(q "select (select count(*) from public.session_room_reservations where room_id = '$held')
  + (select count(*) from public.sessions where room_id = '$held')")" "1"
echo "held: one of twenty holds the room: $(tr -s ' \n' ' ' <"$scratch/held.codes")"

# (P) reservations against a booking of the room's place
for ((i = 1; i < n; i++)); do reserve "$i" "$placed" >"$scratch/place.$i.sql"; done
booking 0 >"$scratch/place.0.sql"
all place
expect "one of nineteen reservations and a booking holds the place" "$won" "1"
only_codes place 'DKO17|DKK37'
expect "never both" "$(q "select (select count(*) from public.session_room_reservations where room_id = '$placed')
  + (select count(*) from public.reservations where office_id = '$office')")" "1"
echo "place: one of twenty holds the place: $(tr -s ' \n' ' ' <"$scratch/place.codes")"

# (M) moves against reservations: the first ten already hold an hour each of the next day
for ((i = 0; i < n; i += 2)); do
  mine=$(uid)
  q "insert into public.session_room_reservations (id, workspace_id, room_id, practitioner_id, purpose, starts_at, ends_at, occupied, reserved_by)
     values ('$mine', '$ws', '$moved', '${teachers[i]}', 'business', $(at "$((24 + i))"), $(at "$((25 + i))"),
             tstzrange($(at "$((24 + i))"), $(at "$((25 + i))")), '${members[i]}')" >/dev/null
  move "$i" "$mine" >"$scratch/move.$i.sql"
  reserve "$((i + 1))" "$moved" >"$scratch/move.$((i + 1)).sql"
done
all move
expect "one of ten moves and ten reservations holds the room" "$won" "1"
only_codes move DKO17
expect "one reservation is held at that time" "$(q "select count(*) from public.session_room_reservations
  where room_id = '$moved' and state = 'reserved' and occupied && tstzrange($(at 9), $(at 12))")" "1"
echo "move: one of twenty holds the room: $(tr -s ' \n' ' ' <"$scratch/move.codes")"
