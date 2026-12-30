#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Two sweeps of one business at the same moment. Three transactions wait to be closed at the security device; the first
# sweep takes two and keeps its database transaction open. The second does not wait for it: it takes the third at once,
# lists none twice and says that two remain. Afterwards each was handed over once, and the next sweep starts with the
# two tried first. A holder that never took its lock fails the script. Fresh ids per run; the cleanup removes the business.
set -euo pipefail
url=${1:?usage: counter_tse_sweep_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
owner=$(uid)
scratch=$(mktemp -d)
cleanup() {
  local original_status=$?
  if [[ -n "${ws:-}" ]]; then
    psql "$url" -X -q -v ON_ERROR_STOP=1 >/dev/null 2>&1 <<SQL ||
delete from public.workspaces where id = '$ws';
SQL
      echo "::warning::closing sweep race fixture cleanup failed" >&2
  fi
  rm -rf "$scratch"
  exit "$original_status"
}
trap cleanup EXIT
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
as_owner="select set_config('request.jwt.claims', '{\"sub\":\"$owner\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', true) \\g /dev/null
set local role authenticated;"
fixture=$(psql "$url" -X -qAt -v ON_ERROR_STOP=1 <<SQL | tail -1
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('$owner', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$owner@closing-race.test', '', now(), now(), now());
begin;
$as_owner
select public.create_workspace('Closing sweep race', 'DE', 'EUR', 'Europe/Berlin', 'dev', false, null) as ws \gset
reset role;
commit;
update public.workspaces
   set feature_flags = coalesce(feature_flags, '{}'::jsonb)
         || '{"invoicing": true, "standaloneInvoicing": true, "services": true, "counterReceipts": true, "counterTillSessions": true}',
       vat_regime = 'vat_registered'
 where id = :'ws';
begin;
$as_owner
select public.counter_till_save_v1(:'ws', gen_random_uuid(), null, 'Kasse 1', null, true) ->> 'till_id' as till \gset
select public.counter_tse_connect_v1(:'ws', gen_random_uuid(), 'test',
  '{"api_key": "key-1", "api_secret": "secret-1", "admin_pin": "123456"}') as connected \gset
reset role;
commit;
insert into public.counter_tse_transactions (workspace_id, transfer_request_id, transfer_kind, draft_revision, till_id, tx_id, signed_data, close_reason)
select :'ws', gen_random_uuid(), 'paid_in', 1, :'till', gen_random_uuid(), '{}', 'cancelled' from generate_series(1, 3);
\echo :ws :till
SQL
)
read -r ws till <<<"$fixture"
for v in "$ws" "$till"; do
  [[ "$v" =~ ^[0-9a-f-]{36}$ ]] || { echo "::error::fixture incomplete: '$fixture'" >&2; exit 1; }
done
# the transactions a sweep handed over, one to a line, then how many it says remain
sweep="select e ->> 'tx_id' from jsonb_array_elements(s.a -> 'pending') e union all select 'remaining ' || (s.a ->> 'remaining')"
sweep="with s as materialized (select public.counter_tse_sweep_v1('$ws', 2) as a) select x.line from s cross join lateral ($sweep) as x (line);"

psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/first" 2>&1 <<SQL &
begin;
$as_owner
$sweep
reset role;
\! touch '$scratch/ready'
select pg_sleep(5) \g /dev/null
commit;
\! touch '$scratch/done'
SQL
holder=$!
for (( i = 0; i < 100; i++ )); do [[ ! -e "$scratch/ready" ]] || break; sleep 0.1; done
[[ -e "$scratch/ready" ]] || { cat "$scratch/first" >&2; echo "::error::the first sweep did not take its rows" >&2; exit 1; }
# a sweep that would wait for the first ends here with an error instead
psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/second" 2>&1 <<SQL || { cat "$scratch/second" >&2; echo "::error::the second sweep failed" >&2; exit 1; }
begin;
set local lock_timeout = '1s';
$as_owner
$sweep
commit;
SQL
expect "the second sweep ends while the first still holds its rows" "$([[ -e "$scratch/done" ]] && echo late || echo early)" "early"
wait "$holder" || { cat "$scratch/first" >&2; echo "::error::the first sweep failed" >&2; exit 1; }
# listed FILE: the transactions of one sweep, sorted
listed() { grep -E '^[0-9a-f-]{36}$' "$1" | sort; }
expect "the first lists two, the second one" "$(listed "$scratch/first" | grep -c .)/$(listed "$scratch/second" | grep -c .)" "2/1"
expect "no transaction is listed twice" "$(sort -u <(listed "$scratch/first") <(listed "$scratch/second") | grep -c .)" "3"
expect "each says what remains beside its own" "$(grep remaining "$scratch/first") $(grep remaining "$scratch/second")" "remaining 1 remaining 2"
expect "all three are marked as tried" "$(q "select count(close_tried_at) from public.counter_tse_transactions where workspace_id = '$ws'")" "3"
psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/third" 2>&1 <<SQL || { cat "$scratch/third" >&2; echo "::error::the third sweep failed" >&2; exit 1; }
begin;
$as_owner
$sweep
commit;
SQL
expect "the next sweep starts with the two tried first" "$(listed "$scratch/third")" "$(listed "$scratch/first")"
echo "closing sweep race: ok"
