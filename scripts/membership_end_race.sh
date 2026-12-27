#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# The end of one membership asked for from two connections at the same moment, in a business where a validator decides it. The
# pgTAP file 1447_membership_end_once runs in one transaction and cannot show it; here each side is its own psql process on
# CI's disposable database.
#   (A) two new requests: the second one WAITS and names the event of the first;
#   (B) one request sent twice: the second one WAITS and gets the first answer again;
#   (C) an app of the last release, which sends no id, beside one that does, in both orders: the second one WAITS and names
#       the event of the first;
#   (D) two requests where nobody decides, one id: the second one WAITS, and the end is made once.
# Each time one event is there and both are answered with it. A holder that never took its lock, a contender that never waited,
# a deadlock or a call of more than 30 s fails the script: nothing here can pass empty. Fresh ids per run; the database is
# disposable, so nothing is cleaned up.
set -euo pipefail
url=${1:?usage: membership_end_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
ws=$(uid); owner=$(uid)
scratch=$(mktemp -d)
cleanup() {
  local original_status=$?
  rm -rf "$scratch"
  exit "$original_status"
}
trap cleanup EXIT
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
as_owner="select set_config('request.jwt.claims', '{\"sub\":\"$owner\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', true); set local role authenticated;"
psql "$url" -X -q -v ON_ERROR_STOP=1 >/dev/null <<SQL
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('$owner', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$owner@end-race.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by)
values ('$ws', 'End race', 'FR', 'EUR', 'Europe/Paris', '$owner');
insert into public.members (workspace_id, user_id, is_owner, is_admin, status) values ('$ws', '$owner', true, true, 'active');
delete from public.validation_policies where workspace_id = '$ws';
insert into public.validation_policies (workspace_id, event_type, required_count, admins_may_validate)
values ('$ws', 'member_status_change', 1, true);
SQL

# member: a new active member; the id.
member() {
  local account id; account=$(uid); id=$(uid)
  q "insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
     values ('$account', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$account@end-race.test', '', now(), now(), now());
     insert into public.members (id, workspace_id, user_id, status) values ('$id', '$ws', '$account', 'active');" >/dev/null
  echo "$id"
}
# ending MEMBER REQUEST: the owner's call, as text. bare MEMBER: the one of an app of the last release.
ending() { echo "$as_owner select 'answer ' || public.request_member_status_change('$1', 'exited', '$2')::text;"; }
bare() { echo "$as_owner select 'answer ' || public.request_member_status_change(p_member_id => '$1', p_status => 'exited')::text;"; }
# event FILE: the event the answer in it names; replayed FILE: how often it says that the answer is the one of before.
event() { sed -n 's/^answer .*"event_id": "\([0-9a-f-]*\)".*/\1/p' "$scratch/$1"; }
replayed() { grep -c '"replayed": true' "$scratch/$1" || true; }
events() { q "select count(*) from public.events where type = 'member_status_change' and subject_member_id = '$1'"; }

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
# race NAME HOLDER CONTENDER: the holder's statements run and its transaction stays open; the contender must be seen waiting
# on a lock. What each one was told is in $scratch/NAME.a and NAME.b afterwards.
race() {
  local name=$1 a b
  rm -f "$scratch/ready"
  psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/$name.a" 2>&1 <<SQL &
begin;
set local statement_timeout = '30s';
$2
reset role;
\! touch '$scratch/ready'
select pg_sleep(3);
commit;
SQL
  a=$!
  wait_marker "$scratch/ready" || { cat "$scratch/$name.a" >&2; exit 1; }
  PGAPPNAME="end-race-$name" psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/$name.b" 2>&1 <<SQL &
\set VERBOSITY verbose
begin;
set local statement_timeout = '30s';
$3
commit;
SQL
  b=$!
  wait_lock "end-race-$name" || { cat "$scratch/$name.b" >&2; exit 1; }
  wait "$a" || { echo "::error::the holder of $name failed" >&2; cat "$scratch/$name.a" >&2; exit 1; }
  wait "$b" || { echo "::error::the second one of $name was refused" >&2; cat "$scratch/$name.b" >&2; exit 1; }
}
# one_waits NAME MEMBER: one event is there, and both answers name it.
one_waits() {
  local id; id=$(q "select id from public.events where type = 'member_status_change' and subject_member_id = '$2' and status = 'pending'")
  expect "$1: one request waits" "$(events "$2")" "1"
  expect "$1: both are answered with it" "$(event "$1.a")/$(event "$1.b")" "$id/$id"
}

# (A) two new requests
m=$(member)
race two-ids "$(ending "$m" "$(uid)")" "$(ending "$m" "$(uid)")"
one_waits two-ids "$m"
echo "two requests: the second one waited and named the event of the first"

# (B) one request twice
m=$(member); call=$(ending "$m" "$(uid)")
race twice "$call" "$call"
one_waits twice "$m"
expect "the second one is the answer of before" "$(replayed twice.a)/$(replayed twice.b)" "0/1"
echo "one request twice: the second one waited and got the first answer"

# (C) with an id and without
m=$(member)
race bare-late "$(ending "$m" "$(uid)")" "$(bare "$m")"
one_waits bare-late "$m"
m=$(member)
race bare-early "$(bare "$m")" "$(ending "$m" "$(uid)")"
one_waits bare-early "$m"
echo "an app without an id: whoever came second named the event of the first"

# (D) nobody decides
q "delete from public.validation_policies where workspace_id = '$ws'"
m=$(member); call=$(ending "$m" "$(uid)")
race at-once "$call" "$call"
expect "the end is made once" "$(events "$m")/$(q "select status from public.members where id = '$m'")" "1/exited"
expect "and the second one is the answer of before" "$(replayed at-once.a)/$(replayed at-once.b)" "0/1"
echo "membership end race: one event each time, and both sides are answered with it"
