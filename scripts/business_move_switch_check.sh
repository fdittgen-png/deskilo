#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# The switch of a business from one server to another (scripts/business_move.py place, out --last, in, release, start, hand-back, wake).
# After each step, each refusal and each repeat it counts on how many of the two servers somebody may write to the business: one while
# it works, none during the switch, never two. Two steps that must not both happen are started at the same moment.
#
# The two databases are copies nobody else uses meanwhile. The second gets a number and an address of its own, as another server has.
set -euo pipefail
usage='usage: business_move_switch_check.sh DATABASE_URL OTHER_DATABASE_URL'
a=${1:?$usage}
b=${2:?$usage}
[[ "$a" != "$b" ]] || { echo "::error::a move needs two databases" >&2; exit 1; }
cd "$(dirname "${BASH_SOURCE[0]}")/.."
scratch=$(mktemp -d)
owner=00000000-0000-4000-8000-00000000d0e1
# an account has another number on each server
operator_a=00000000-0000-4000-8000-00000000d0e5
operator_b=00000000-0000-4000-8000-00000000d0e6
anna=00000000-0000-4000-8000-00000000d0f1
bert_a=00000000-0000-4000-8000-00000000d0f2
bert_b=00000000-0000-4000-8000-00000000d0f3
carla_a=00000000-0000-4000-8000-00000000d0f4
carla_b=00000000-0000-4000-8000-00000000d0f5
stranger=00000000-0000-4000-8000-00000000d0f6
export BUSINESS_MOVE_LEFT_FILE="$scratch/left.json"
# shellcheck source=scripts/lib/business_move_shared.sh
check='business move switch' && . scripts/lib/business_move_shared.sh
number_b=$(sql "$b" "select installation_id from public.installation_identity;")
tidy() {
  sql "$1" "begin;
set local session_replication_role = replica;
delete from public.business_move_codes; delete from public.business_move_tries;
delete from public.business_places; delete from public.business_departures; delete from public.business_move_passes;
delete from public.platform_admins where user_id in ('$operator_a', '$operator_b');
delete from public.push_config where anon_key = 'move switch check';
commit;" > /dev/null
  take_away "$1"
}
cleanup() {
  local original_status=$?
  { tidy "$a" && tidy "$b" && number "$b" "$number_b"; } || { echo "::error::the databases were not left as they were" >&2; original_status=1; }
  rm -rf "$scratch"
  exit "$original_status"
}
# number DATABASE ID: the number the server says of itself.
number() { sql "$1" "begin; set local session_replication_role = replica; update public.installation_identity set installation_id = '$2'; commit;" > /dev/null; }
trap cleanup EXIT

# as_person DATABASE PERSON SQL: what the statement answers a person signed in with the second factor.
as_person() {
  sql "$1" "begin;
do \$\$ begin perform set_config('request.jwt.claims', '{\"sub\": \"$2\", \"role\": \"authenticated\", \"aal\": \"aal2\"}', true); end \$\$;
set local role authenticated;
$3
commit;"
}
# writers EXPECTED LABEL: on how many servers the business takes a write just now.
writers() {
  local n=0 db
  for db in "$a" "$b"; do
    [[ "$(sql "$db" "begin; update public.workspaces set name = name where id = '$business' returning 'written'; rollback;" 2> /dev/null)" != written ]] || n=$((n + 1))
  done
  [[ "$n" == "$1" ]] || fail "$2: $n server(s) take a write, expected $1"
}
# step LABEL CODE WORDS WRITERS: how the last run ended, and who may write afterwards.
step() { ends "$1" "$2" "$3"; writers "$4" "$1"; }
on_a() { BUSINESS_MOVE_PASS=$pass_a move "$a" "$@"; }
on_b() { BUSINESS_MOVE_PASS=$pass_b move "$b" "$@"; }
# code_of PERSON: the code as the old server keeps it. confirms PERSON CODE: what the new server answers who shows it.
code_of() { sql "$a" "select code from public.business_move_codes where user_id = '$1';"; }
confirms() { as_person "$b" "$1" "select public.business_move_confirm_v1('$2')::text;"; }
# refused LABEL ANSWER DKCODE REASON
refused() { [[ "$2" == *"\"refused\": \"$3\""* && "$2" == *"\"reason\": \"$4\""* ]] || fail "$1: $2"; echo "$1: $3, $4"; }
# waits_for DATABASE NAME CONDITION: until the session with this application name is there and waits so.
waits_for() {
  for _ in $(seq 100); do
    [[ "$(sql "$1" "select count(*) from pg_stat_activity where application_name = '$2' and $3;")" == 0 ]] || return 0
    sleep 0.1
  done
  fail "$2 never waited: $3"
}
wake_a() { as_person "$a" "$operator_a" "select public.operator_wake_business_v1('$business') ->> 'at_rest';"; }

tidy "$a"
tidy "$b"
psql "$a" -X -q -v ON_ERROR_STOP=1 < supabase/restore/seed.sql > /dev/null
business=$(sql "$a" "select id from public.workspaces where name = 'Restore A';")
at_home=$(sql "$a" "select user_id from public.members where workspace_id = '$business' and is_owner;")
number "$b" 00000000-0000-4000-8000-00000000d0b0
for db in "$a" "$b"; do
  operator=$([[ "$db" == "$a" ]] && echo "$operator_a" || echo "$operator_b")
  sign_up "$db" "$operator" move-operator
  address=$([[ "$db" == "$a" ]] && echo https://old.example || echo https://new.example)
  sql "$db" "insert into public.platform_admins (user_id) values ('$operator');
delete from public.push_config;
insert into public.push_config (id, functions_url, anon_key) values (true, '$address/functions/v1', 'move switch check');" > /dev/null
done
sign_up "$a" "$anna" move-anna
sign_up "$a" "$bert_a" move-bert
sign_up "$a" "$carla_a" move-carla
sign_up "$b" "$owner" move-owner
sign_up "$b" "$bert_b" move-bert
sign_up "$b" "$carla_b" move-carla
sign_up "$b" "$stranger" move-stranger
sql "$a" "insert into public.members (workspace_id, user_id, status) values ('$business', '$anna', 'active'), ('$business', '$bert_a', 'active'), ('$business', '$carla_a', 'active');
insert into public.bi_views (workspace_id, user_id, scope, name, definition)
values ('$business', '$bert_a', 'private', 'View of Bert', '{\"v\": 1, \"cards\": [\"capacity.seat_utilisation\"]}');" > /dev/null
pass_a=$(as_person "$a" "$operator_a" "select public.operator_move_pass_v1() ->> 'pass';")
pass_b=$(as_person "$b" "$operator_b" "select public.operator_move_pass_v1() ->> 'pass';")
writers 1 'before the move'

# to_the_place: B makes a place, the owner agrees on A, and the business rests there long enough. The place in place.
to_the_place() {
  on_b place "$business" --name 'New house' --country DE --key publishable
  step 'a place is made' 0 '"hand_back"' 1
  local text
  text=$(tail -1 <<< "$said")
  place=$(python3 -c 'import json, sys; print(json.loads(sys.argv[1])["place"])' "$text")
  on_a out "$business" "$scratch/early" --last "$place"
  step 'a last copy without the yes of the owner' 1 'not_agreed' 1
  as_person "$a" "$at_home" "select public.business_move_agree_v1('$business', '$text') ->> 'address';" > /dev/null
  as_person "$a" "$operator_a" "select public.operator_rest_business_v1('$business', 'moving_away') ->> 'reason';" > /dev/null
  writers 0 'the business rests'
  on_a out "$business" "$scratch/early" --last "$place"
  step 'a last copy too early' 1 'too_early' 0
  [[ ! -e "$scratch/early" ]] || fail 'a refused copy left a folder'
  sql "$a" "update public.businesses_at_rest set rested_at = rested_at - interval '3 hours' where workspace_id in (select x.id from public.workspaces w join public.workspaces x on x.id = w.id or x.pair_id = w.pair_id where w.id = '$business');" > /dev/null
}
# last_copy FOLDER, and arrives FOLDER: the last copy, and its way into B. The receipt in receipt.
last_copy() { on_a out "$business" "$scratch/$1" --last "$place"; step "the last copy $1" 0 'This is the last copy' 0; }
arrives() { on_b in "$scratch/$1" --owner "$owner"; step "the copy $1 arrives" 0 'arrived: move' 0; receipt=$(grep '"copy"' <<< "$said"); }
hands_back() { on_b hand-back "$place" <<< 'Restore A'; ends 'the copy is handed back' 0 'Handed back'; code_back=$(tail -1 <<< "$said"); }

# 1. An older copy, and waking before the server let go.
to_the_place
last_copy first
arrives first
on_b start "$place" <<< ''
step 'a start without a release' 1 '(DKR27, release)' 0
last_copy second
on_b in "$scratch/second" --owner "$owner"
step 'a second copy at the same place' 1 'another copy lies' 0
on_a release "$receipt"
step 'the receipt of the older copy' 1 'DKR27, receipt' 0
[[ "$(wake_a)" == false ]] || fail 'the business was not woken'
writers 1 'woken before the release'
on_a release "$receipt"
step 'a release after waking' 1 'no_copy' 1
on_b start "$place" <<< 'the old copy'
step 'the old copy after waking' 1 'DKR27, release' 1
hands_back
writers 1 'handed back before the release'
on_b in "$scratch/first" --owner "$owner"
step 'a place that was closed' 1 'the place is closed' 1

# 2. Somebody leaves after the last copy; then all the way to the release, and back.
to_the_place
last_copy third
arrives third
as_person "$a" "$anna" "select public.leave_workspace('$business');" > /dev/null
on_a release "$receipt"
step 'somebody left after the last copy' 1 'DKR27, changed' 0
hands_back
on_a wake "$business" "$place" <<< "$code_back"
step 'a hand-back code where nothing was let go' 1 'not_released' 0
[[ "$(wake_a)" == false ]] || fail 'the business was not woken'
to_the_place
last_copy fourth
on_a in "$scratch/fourth" --owner "$at_home"
step 'the copy at another server' 1 'not on this server' 0
arrives fourth
older=$(code_of "$bert_a")
[[ "$older" =~ ^[0-9a-f]{32}$ ]] || fail 'the last copy made no code for a member'
! grep -rq "$older" "$scratch/fourth" || fail 'a code stands in the copy'
refused 'a code before the start' "$(confirms "$bert_b" "$older")" DKR31 arrived
! as_person "$a" "$bert_a" "select public.business_move_code_v1('$business');" > "$scratch/early.log" 2>&1 || fail 'a code was shown before the release'
grep -q 'the business has not moved' "$scratch/early.log" || fail "a code before the release: $(cat "$scratch/early.log")"
on_a release "${receipt/\"rows\": /\"rows\": 1}"
step 'a changed receipt' 1 'DKR27, receipt' 0
on_a release "$receipt"
step 'the old server lets go' 0 'let it go' 0
release=$(tail -1 <<< "$said")
on_a release "$receipt"
step 'the answer was lost: asked again' 0 'let it go' 0
[[ "$(tail -1 <<< "$said")" == "$release" ]] || fail 'asked again it shows another release'
on_a left
step 'the server knows who left' 0 '1 business(es) left' 0
! wake_a > /dev/null 2>&1 || fail 'a business that was let go was woken'
writers 0 'waking after the release'
on_a wake "$business" "$place" <<< 'not the code'
step 'a wrong code of the hand-back' 1 'DKR27, code' 0
hands_back
writers 0 'handed back after the release'
on_b start "$place" <<< "$release"
step 'a start after the hand-back' 1 'handed_back' 0
on_b hand-back "$place"
step 'the hand-back asked again' 0 "$code_back" 0
on_a wake "$business" "$place" <<< "$code_back"
step 'the old server goes on with the code' 0 'goes on here' 1
on_a wake "$business" "$place" <<< "$code_back"
step 'the code asked again' 0 'nothing was written' 1

# 3. Letting go and waking at the same moment: one of them.
to_the_place
last_copy fifth
arrives fifth
{ BUSINESS_MOVE_PASS=$pass_a BUSINESS_MOVE_DATABASE_URL="$a" python3 -B scripts/business_move.py release "$receipt" > "$scratch/release.log" 2>&1 && echo yes || echo no; } > "$scratch/release.end" &
{ wake_a > /dev/null 2>&1 && echo yes || echo no; } > "$scratch/wake.end" &
wait
both="$(cat "$scratch/release.end")$(cat "$scratch/wake.end")"
case "$both" in
  yesno) writers 0 'letting go won' ;;
  noyes) writers 1 'waking won' ;;
  *) fail "letting go and waking at once: $both, $(cat "$scratch/release.log")" ;;
esac
echo "letting go and waking at the same moment: $both"
hands_back
if [[ "$both" == yesno ]]; then
  on_a wake "$business" "$place" <<< "$code_back"
  step 'the old server goes on' 0 'goes on here' 1
fi

# 4. The start and the hand-back at the same moment, until the start has won; then nothing leads back.
won=''
for round in 1 2 3; do
  to_the_place
  last_copy "round-$round"
  arrives "round-$round"
  on_a release "$receipt"
  step 'the old server lets go' 0 'let it go' 0
  release=$(tail -1 <<< "$said")
  if [[ "$round" == 3 ]]; then
    on_b start "$place" <<< "$release"
    step 'the business starts' 0 'started on' 1
    won=start
    break
  fi
  export BUSINESS_MOVE_DATABASE_URL="$b" BUSINESS_MOVE_PASS="$pass_b"
  { python3 -B scripts/business_move.py start "$place" <<< "$release" > "$scratch/start.log" 2>&1 && echo yes || echo no; } > "$scratch/start.end" &
  { python3 -B scripts/business_move.py hand-back "$place" <<< 'Restore A' > "$scratch/back.log" 2>&1 && echo yes || echo no; } > "$scratch/back.end" &
  wait
  unset BUSINESS_MOVE_DATABASE_URL BUSINESS_MOVE_PASS
  both="$(cat "$scratch/start.end")$(cat "$scratch/back.end")"
  echo "the start and the hand-back at the same moment: $both"
  case "$both" in
    yesno) writers 1 'the start won'; won=start; break ;;
    noyes) writers 0 'the hand-back won' ;;
    *) fail "the start and the hand-back at once: $both, $(cat "$scratch/start.log" "$scratch/back.log")" ;;
  esac
  on_a wake "$business" "$place" <<< "$(tail -1 "$scratch/back.log")"
  step 'the old server goes on' 0 'goes on here' 1
done
[[ "$won" == start ]] || fail 'the business never started'
[[ "$(sql "$b" "select count(*) from public.businesses_at_rest where workspace_id = '$business';")" == 0 ]] || fail 'the business still rests on the new server'
on_b start "$place" <<< "$release"
step 'the answer of the start was lost: asked again' 0 'nothing was written now' 1
on_b hand-back "$place" <<< 'Restore A'
step 'a hand-back after the start' 1 'DKR27, started' 1
on_a release "$receipt"
step 'the release asked for after the start' 0 "$release" 1

# 5. The members confirm who they are, each with the own code from the old server.
code_bert=$(as_person "$a" "$bert_a" "select public.business_move_code_v1('$business') ->> 'code';")
code_carla=$(as_person "$a" "$carla_a" "select public.business_move_code_v1('$business') ->> 'code';")
[[ "$code_bert" =~ ^[0-9a-f]{32}$ && "$code_bert" != "$code_carla" && "$code_bert" != "$older" ]] || fail 'the codes are not one new code for each member'
! as_person "$a" "$anna" "select public.business_move_code_v1('$business');" > /dev/null 2>&1 || fail 'somebody who left was shown a code'
refused 'a code of an older last copy' "$(confirms "$bert_b" "$older")" DKR28 unknown
said=$(confirms "$bert_b" "$code_bert")
[[ "$said" == *'"confirmed": true'* ]] || fail "a member with the own code: $said"
[[ "$(confirms "$bert_b" "$code_bert")" == "$said" ]] || fail 'the same call answers something else'
[[ "$(sql "$b" "select count(*) from public.members where workspace_id = '$business' and user_id = '$bert_b';")" == 1 ]] || fail 'the member is not at home on the new server'
[[ "$(sql "$b" "select count(*) from public.bi_views where workspace_id = '$business' and user_id = '$bert_b' and name = 'View of Bert';")" == 1 ]] || fail 'the row that waited is not in its table'
refused 'a code somebody used' "$(confirms "$stranger" "$code_bert")" DKR29 used
refused 'the code of another member' "$(confirms "$bert_b" "$code_carla")" DKR30 member_already
# Two accounts with one code: the first holds its answer back, the second has to wait for it and gets no place.
PGAPPNAME=move-first as_person "$b" "$carla_b" "select public.business_move_confirm_v1('$code_carla')::text; select pg_sleep(4);" > "$scratch/first.log" 2>&1 &
waits_for "$b" move-first "wait_event = 'PgSleep'"
PGAPPNAME=move-second confirms "$stranger" "$code_carla" > "$scratch/second.log" 2>&1 &
waits_for "$b" move-second "wait_event_type = 'Lock'"
wait
grep -q '"confirmed": true' "$scratch/first.log" || fail "the first of two: $(cat "$scratch/first.log")"
refused 'two accounts with one code at once' "$(cat "$scratch/second.log")" DKR29 used
[[ "$(sql "$b" "select count(*) from public.members where workspace_id = '$business' and user_id = '$stranger';")" == 0 ]] || fail 'the second got a place'
writers 1 'after the confirmations'

# A restored backup of the old server, from before it let go: the file outside the database knows better.
sql "$a" "delete from public.business_departures where place_id = '$place';" > /dev/null
on_a left
ends 'a restored server is found out' 1 'put it to rest at once'
echo "business move switch: never did two servers take a write, and each code let one member in"
