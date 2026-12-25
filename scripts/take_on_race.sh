#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# A file from another system is applied by two connections at once (1380), and one is taken
# back by two (1381). Suppliers are taken, because their writer has
# no request id of its own: only the file's own record of what it wrote keeps a line from being written twice. (A) Both
# apply the same file: the holder keeps its transaction open, the contender WAITS and then finds nothing left to write.
# (B) Two files that both bring the key K-1 are applied at once: the contender WAITS and then knows the key, with the
# holder's record. (C) One stock file is taken back twice at once: the contender WAITS and finds nothing left to take
# back, so each opening goes out once. A holder that never took its lock, or a contender that never waited, fails the script. Fresh ids per
# run; the cleanup removes the business.
set -euo pipefail
url=${1:?usage: take_on_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
owner=$(uid)
scratch=$(mktemp -d)
cleanup() {
  local original_status=$?
  if [[ -n "${ws:-}" ]]; then
    psql "$url" -X -q -v ON_ERROR_STOP=1 >/dev/null 2>&1 <<SQL ||
begin;
-- the business goes with its last owner
alter table public.members disable trigger members_protect_last_owner;
delete from public.workspaces where id = '$ws';
alter table public.members enable trigger members_protect_last_owner;
commit;
SQL
      echo "::warning::take-on race fixture cleanup failed" >&2
  fi
  rm -rf "$scratch"
  exit "$original_status"
}
trap cleanup EXIT
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
as_owner="select set_config('request.jwt.claims', '{\"sub\":\"$owner\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', true); set local role authenticated;"
fixture=$(psql "$url" -X -qAt -v ON_ERROR_STOP=1 <<SQL | tail -1
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('$owner', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$owner@take-on-race.test', '', now(), now(), now());
begin;
$as_owner
select public.create_workspace('Take-on race', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null) as ws \gset
reset role;
commit;
update public.workspaces set feature_flags = coalesce(feature_flags, '{}'::jsonb) || '{"purchases": true, "supplyExpenses": true}' where id = :'ws';
begin;
$as_owner
select public.take_on_stage_v1(:'ws', gen_random_uuid(), 'suppliers', 'one.csv', repeat('a', 64),
  '[{"key": "S-1", "name": "One"}, {"key": "S-2", "name": "Two"}, {"key": "S-3", "name": "Three"}]') ->> 'batch_id' as one \gset
select public.take_on_stage_v1(:'ws', gen_random_uuid(), 'suppliers', 'two.csv', repeat('b', 64),
  '[{"key": "K-1", "name": "Left"}]') ->> 'batch_id' as two \gset
select public.take_on_stage_v1(:'ws', gen_random_uuid(), 'suppliers', 'three.csv', repeat('c', 64),
  '[{"key": "K-1", "name": "Right"}]') ->> 'batch_id' as three \gset
select public.take_on_check_v1(:'ws', b::uuid) from unnest(array[:'one', :'two', :'three']) b;
reset role;
commit;
\echo :ws :one :two :three
SQL
)
read -r ws one two three <<<"$fixture"
for v in "$ws" "$one" "$two" "$three"; do
  [[ "$v" =~ ^[0-9a-f-]{36}$ ]] || { echo "::error::fixture incomplete: '$fixture'" >&2; exit 1; }
done
# apply BATCH: the file is applied; what it says is its state, how many lines are accepted and how many are known
apply() {
  echo "$as_owner select concat_ws(' ', 'said', a ->> 'state', a #>> '{counts,accepted}', a #>> '{counts,known}', a ->> 'to_write') from public.take_on_apply_v1('$ws', '$1') a;"
}
suppliers() { q "select count(*) from public.suppliers where workspace_id = '$ws' and name in ($1)"; }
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

# race NAME HOLDER CONTENDER: the holder keeps its transaction open until the contender waits for it
race() {
  psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/holder_$1" 2>&1 <<SQL &
begin;
$2
reset role;
\! touch '$scratch/ready_$1'
select pg_sleep(5);
commit;
SQL
  local holder=$!
  wait_marker "$scratch/ready_$1"
  PGAPPNAME="take-on-race-$1" psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/contender_$1" 2>&1 <<SQL &
\set VERBOSITY verbose
begin;
$3
commit;
SQL
  local contender=$!
  wait_lock "take-on-race-$1"
  wait "$holder"
  wait "$contender" || true
}

# says SIDE RACE WORDS: what a side of a race answered
says() {
  grep -qx "$3" "$scratch/$1_$2" || { echo "::error::the $1 of race $2 did not answer '$3'" >&2; cat "$scratch/$1_$2" >&2; exit 1; }
}

# (A) one file, two connections
race a "$(apply "$one")" "$(apply "$one")"
says holder a "said applied 3 0 0"
says contender a "said applied 3 0 0"
expect "each line of the file is one supplier" "$(suppliers "'One', 'Two', 'Three'")" "3"
expect "and each line names its own" "$(q "select count(distinct record_id) from public.take_on_rows where batch_id = '$one' and applied_at is not null")" "3"

# (B) two files with one key
race b "$(apply "$two")" "$(apply "$three")"
says holder b "said applied 1 0 0"
says contender b "said applied 0 1 0"
expect "a key two files bring is one supplier" "$(suppliers "'Left', 'Right'")" "1"
expect "which both lines name" "$(q "select count(distinct record_id) from public.take_on_rows where batch_id in ('$two', '$three')")" "1"

# (C) one stock file is taken back by two connections: each opening goes out once
stock=$(psql "$url" -X -qAt -v ON_ERROR_STOP=1 -v ws="$ws" <<SQL | tail -1
update public.workspaces set feature_flags = feature_flags || '{"stockManagement": true, "stockLots": true, "services": true}' where id = :'ws';
insert into public.stock_locations (workspace_id, kind, code, name) values (:'ws', 'warehouse', 'RACE', 'Race');
begin;
$as_owner
select public.take_on_stage_v1(:'ws', gen_random_uuid(), 'items', 'items.csv', repeat('d', 64),
  '[{"key": "I-1", "name": "Tea", "unit": "piece"}, {"key": "I-2", "name": "Chair", "unit": "piece"}]') ->> 'batch_id' as items \gset
select public.take_on_check_v1(:'ws', :'items') is null as checked \gset
select public.take_on_apply_v1(:'ws', :'items') is null as applied \gset
select public.take_on_stage_v1(:'ws', gen_random_uuid(), 'stock', 'stock.csv', repeat('e', 64),
  '[{"item": "I-1", "place": "RACE", "quantity": "3"}, {"item": "I-2", "place": "RACE", "quantity": "4"}]') ->> 'batch_id' as stock \gset
select public.take_on_check_v1(:'ws', :'stock') is null as checked \gset
select public.take_on_apply_v1(:'ws', :'stock') is null as applied \gset
reset role;
commit;
\echo :stock
SQL
)
[[ "$stock" =~ ^[0-9a-f-]{36}$ ]] || { echo "::error::stock fixture incomplete: '$stock'" >&2; exit 1; }
openings() { q "select count(*) from public.stock_movements m join public.stock_locations l on l.id = m.$1 where m.workspace_id = '$ws' and l.kind = 'opening'"; }
expect "two openings came in" "$(openings from_location_id)" "2"
undo="$as_owner select concat_ws(' ', 'said', a ->> 'state', a ->> 'written') from public.take_on_undo_v1('$ws', '$stock') a;"
race c "$undo" "$undo"
says holder c "said undone 0"
says contender c "said undone 0"
expect "each opening went out once" "$(openings to_location_id)" "2"
expect "and no goods are left" "$(q "select coalesce(sum(b.quantity), 0)::int from public.stock_balances b join public.stock_locations l on l.id = b.location_id where b.workspace_id = '$ws' and l.code = 'RACE'")" "0"
echo "take-on race: ok"
