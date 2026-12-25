#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# A movement of the bank is booked as a cost without a bill. Two people who press
# at the same moment both lock the movement: the second waits for the first and
# then reads what is left, never passes beside it. A single pgTAP transaction
# cannot show a race, so each contender is its own psql process on CI's
# disposable database.
#   The first books the 18.90; the second waits and is refused with DKB01.
#   Afterwards the movement carries one entry of 18.90.
# The business is a live one (environment 'prod'): money of a practice business is
# not what this protects. A holder that never took its lock or a contender that
# never waited fails the script: nothing here can pass empty. Fresh ids per run.
set -euo pipefail
url=${1:?usage: bank_line_entry_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
owner=$(uid)
scratch=$(mktemp -d)
cleanup() {
  local original_status=$?
  if [[ -n "${ws:-}" ]]; then
    psql "$url" -X -q -v ON_ERROR_STOP=1 >/dev/null 2>&1 <<SQL ||
delete from public.workspaces where id = '$ws';
SQL
      echo "::warning::bank line entry race fixture cleanup failed" >&2
  fi
  rm -rf "$scratch"
  exit "$original_status"
}
trap cleanup EXIT
fixture=$(psql "$url" -X -qAt -v ON_ERROR_STOP=1 <<SQL | tail -1
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', u || '@entry-race.test', '', now(), now(), now()
  from unnest(array['$owner']::uuid[]) u;
begin;
select set_config('request.jwt.claims', '{"sub":"$owner","role":"authenticated","aal":"aal2"}', true);
set local role authenticated;
select public.create_workspace('Entry race', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null) as ws \gset
reset role;
commit;
update public.workspaces
   set environment = 'prod', feature_flags = coalesce(feature_flags, '{}'::jsonb)
       || '{"moneyTab": true, "invoicing": true, "bankImport": true, "standaloneInvoicing": true}'
 where id = :'ws';
delete from public.validation_policies where workspace_id = :'ws';
insert into public.bank_statements (workspace_id, format, account, currency, source_sha256, period_from, period_to)
values (:'ws', 'camt053', 'FR7630006000011234567890189', 'EUR', repeat('a', 64), '2026-10-01', '2026-10-31') returning id as st \gset
insert into public.bank_statement_lines (statement_id, workspace_id, account, position, booking_date, value_date,
                                         amount_cents, currency, transaction_id, reference, line_hash)
values (:'st', :'ws', 'FR7630006000011234567890189', 1, '2026-10-21', '2026-10-21', -1890, 'EUR', 'ENR1', 'ENR1', repeat('b', 64))
returning id as line \gset
select id as cat from public.expense_categories where workspace_id = :'ws' and code = 'bank_charges' \gset
\echo :ws :line :cat
SQL
)
read -r ws line cat <<<"$fixture"
for v in "$ws" "$line" "$cat"; do
  [[ "$v" =~ ^[0-9a-f-]{36}$ ]] || { echo "::error::fixture incomplete: '$fixture'" >&2; exit 1; }
done
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
as_owner="select set_config('request.jwt.claims', '{\"sub\":\"$owner\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', true); set local role authenticated;"
# book: books the movement as bank charges
book() { echo "$as_owner select 'booked' from (select public.book_bank_line_v1('$line', '$cat', null, '', '$(uid)')) x;"; }
# entries: how many entries the movement carries and what they are together
entries() { q "select count(*) || ' ' || coalesce(sum(amount_cents), 0) from public.bank_line_entries where line_id = '$line'"; }
expect "before: nothing is booked" "$(entries)" "0 0"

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
# race NAME HOLDER-SQL CONTENDER-SQL: the holder commits while the contender waits for it
race() {
  psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/$1-holder" 2>&1 <<SQL &
begin;
$2
reset role;
\! touch '$scratch/$1-ready'
select pg_sleep(4);
commit;
SQL
  local holder=$!
  wait_marker "$scratch/$1-ready"
  PGAPPNAME="entry-race-$1" psql "$url" -X -qAt -v ON_ERROR_STOP=1 -v VERBOSITY=verbose >"$scratch/$1-contender" 2>&1 <<SQL &
begin;
$3
commit;
SQL
  local contender=$!
  wait_lock "entry-race-$1"
  wait "$holder"
  wait "$contender" || true
  grep -qx booked "$scratch/$1-holder" || { echo "::error::race $1: the holder did not book" >&2; cat "$scratch/$1-holder" >&2; exit 1; }
}

race once "$(book)" "$(book)"
grep -q DKB01 "$scratch/once-contender" || {
  echo "::error::the second was not refused as DKB01" >&2; cat "$scratch/once-contender" >&2; exit 1
}
expect "one entry of the movement" "$(entries)" "1 1890"
echo "bank line entry race: a movement is booked once, and the other is refused after waiting"
