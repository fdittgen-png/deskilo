#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Two people create a business at the same moment on a server with a set number of businesses (1487).
# (A) One place is left: the holder takes it and keeps its transaction open, the contender WAITS and is then refused
# (DKR05, full); one business is there and nothing of the other. (B) Two places are left: the contender WAITS and is then
# created too. A holder that never took its lock, or a contender that never waited, fails the script. Fresh ids per run;
# the cleanup makes room again and removes the businesses.
set -euo pipefail
url=${1:?usage: room_for_businesses_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
first=$(uid)
second=$(uid)
scratch=$(mktemp -d)
cleanup() {
  local original_status=$?
  # the next script uses this copy of the database too: it finds room, whatever becomes of the two people's businesses
  psql "$url" -X -q -v ON_ERROR_STOP=1 -c "select public.store_setting(null, 'instance.max_businesses', '500'::jsonb, 'race', null)" >/dev/null ||
    { echo "::error::the server was left without room" >&2; original_status=1; }
  psql "$url" -X -q -v ON_ERROR_STOP=1 >/dev/null <<SQL ||
begin;
alter table public.members disable trigger user;
delete from public.members where workspace_id in (select id from public.workspaces where created_by in ('$first', '$second'));
alter table public.members enable trigger user;
delete from public.workspaces where created_by in ('$first', '$second');
commit;
SQL
    echo "::warning::room for businesses race fixture cleanup failed" >&2
  rm -rf "$scratch"
  exit "$original_status"
}
trap cleanup EXIT
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
psql "$url" -X -q -v ON_ERROR_STOP=1 <<SQL
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select u.id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', u.id || '@room-race.test', '', now(), now(), now()
  from (values ('$first'::uuid), ('$second'::uuid)) u(id);
SQL
# room N: the server takes N businesses more than it holds now
room() {
  q "select public.store_setting(null, 'instance.max_businesses', to_jsonb(public.instance_business_count() + $1), 'race', null)" >/dev/null
}
# create PERSON NAME: a business with its test copy, as the app sends it
create() {
  echo "select set_config('request.jwt.claims', '{\"sub\":\"$1\",\"role\":\"authenticated\",\"aal\":\"aal1\"}', true); set local role authenticated;"
  echo "select 'created ' || (public.create_workspace_once(gen_random_uuid(), '$2', 'FR', 'EUR', 'Europe/Paris', 'dev', true) is not null);"
}
made() { q "select count(*) from public.workspaces where created_by in ('$first', '$second') and name = '$1'"; }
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

# race NAME: the first person's transaction stays open until the second person's creation waits for it
race() {
  psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/holder_$1" 2>&1 <<SQL &
begin;
$(create "$first" "Holder $1")
reset role;
\! touch '$scratch/ready_$1'
select pg_sleep(5);
commit;
SQL
  local holder=$!
  wait_marker "$scratch/ready_$1"
  PGAPPNAME="room-race-$1" psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/contender_$1" 2>&1 <<SQL &
\set VERBOSITY verbose
begin;
$(create "$second" "Contender $1")
commit;
SQL
  local contender=$!
  wait_lock "room-race-$1"
  wait "$holder"
  wait "$contender" || true
  grep -qx "created true" "$scratch/holder_$1" || { echo "::error::the holder created nothing" >&2; cat "$scratch/holder_$1" >&2; exit 1; }
}

# (A) one place for two
room 1
race a
grep -q "DKR05" "$scratch/contender_a" || { echo "::error::the contender was not refused" >&2; cat "$scratch/contender_a" >&2; exit 1; }
expect "the last place is taken once, a business and its test copy" "$(made 'Holder a')" "2"
expect "nothing is left of the one refused" "$(made 'Contender a')" "0"
expect "the server is full, not more" "$(q "select public.instance_business_count() = (public.setting_value(null, 'instance.max_businesses') #>> '{}')::int")" "t"

# (B) two places for two
room 2
race b
grep -qx "created true" "$scratch/contender_b" || { echo "::error::the contender was not created" >&2; cat "$scratch/contender_b" >&2; exit 1; }
expect "both are there" "$(made 'Holder b') $(made 'Contender b')" "2 2"
echo "room for businesses race: ok"
