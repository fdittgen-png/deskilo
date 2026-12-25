#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# A movement of the bank is booked as a cost or as an income without a bill. Two
# people who press at the same moment both lock the movement: the second waits
# for the first and then reads what is left, never passes beside it. A single
# pgTAP transaction cannot show a race, so each contender is its own psql process
# on CI's disposable database.
#   once      The first books the 18.90; the second waits and is refused with DKB01.
#   booked    The first books 100.00 received as an income; the second, who gives
#             it to an invoice, is refused with DKB01 and the invoice stays unpaid.
#   matched   The first gives 100.00 to that invoice; the second, who books it as
#             an income, is refused with DKB01 and nothing is booked.
#   back      The first takes the 18.90 back; the second waits and books them anew:
#             one entry stands, the one taken back and its undoing are history.
# The business is a live one (environment 'prod'): money of a practice business is
# not what this protects. A holder that never took its lock or a contender that
# never waited fails the script: nothing here can pass empty. Fresh ids per run.
set -euo pipefail
url=${1:?usage: bank_line_entry_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
owner=$(uid); ada=$(uid); inv=$(uid)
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
  from unnest(array['$owner','$ada']::uuid[]) u;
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
insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (:'ws', '$ada', false, false, 'active', '2026-01-01');
insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency,
                             member_name, workspace_name, issuer_name, signature, kind, source, service_date, due_on)
select '$inv', :'ws', m.id, o.id, 'I-A', 'Coffee', '[]'::jsonb, 10000, 'EUR', 'Synthetic customer', 'Entry race',
       'Synthetic owner', 'sig', 'full', 'standalone', '2026-10-01', '2026-10-31'
  from public.members m join public.members o on o.workspace_id = m.workspace_id and o.user_id = '$owner'
 where m.workspace_id = :'ws' and m.user_id = '$ada';
insert into public.bank_statements (workspace_id, format, account, currency, source_sha256, period_from, period_to)
values (:'ws', 'camt053', 'FR7630006000011234567890189', 'EUR', repeat('a', 64), '2026-10-01', '2026-10-31') returning id as st \gset
insert into public.bank_statement_lines (statement_id, workspace_id, account, position, booking_date, value_date,
                                         amount_cents, currency, transaction_id, reference, line_hash)
select :'st', :'ws', 'FR7630006000011234567890189', n, '2026-10-21', '2026-10-21', case when n = 1 then -1890 else 10000 end, 'EUR',
       'ENR' || n, 'ENR' || n, repeat(n::text, 64)
  from generate_series(1, 3) n;
select (array_agg(id order by position))[1] as line, (array_agg(id order by position))[2] as income, (array_agg(id order by position))[3] as given
  from public.bank_statement_lines where statement_id = :'st' \gset
select id as cat from public.expense_categories where workspace_id = :'ws' and code = 'bank_charges' \gset
\echo :ws :line :cat :income :given
SQL
)
read -r ws line cat income given <<<"$fixture"
for v in "$ws" "$line" "$cat" "$income" "$given"; do
  [[ "$v" =~ ^[0-9a-f-]{36}$ ]] || { echo "::error::fixture incomplete: '$fixture'" >&2; exit 1; }
done
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
as_owner="select set_config('request.jwt.claims', '{\"sub\":\"$owner\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', true); set local role authenticated;"
# book: books the 18.90 as bank charges; undo: takes that entry back
book() { echo "$as_owner select 'done' from (select public.book_bank_line_v1('$line', '$cat', null, '', '$(uid)')) x;"; }
undo() { echo "$as_owner select 'done' from (select public.unbook_bank_line_v1('$line', 'wrong', '$(uid)')) x;"; }
# earn LINE: books money in as an income; give LINE: gives it to the invoice of 100.00
earn() { echo "$as_owner select 'done' from (select public.book_bank_line_v1('$1', null, null, '', '$(uid)')) x;"; }
give() { echo "$as_owner select 'done' from (select public.allocate_bank_line_v1('$1', '[{\"invoice_id\": \"$inv\", \"amount_cents\": 10000, \"due_cents\": 10000}]', 'race', '$(uid)')) x;"; }
# standing LINE: how many entries stand on the movement and what they are together, then how many rows it has in all
standing() { q "select (select count(*) || ' ' || coalesce(sum(amount_cents), 0) from public.bank_line_entries_of('$1')) || ' ' || (select count(*) from public.bank_line_entries where line_id = '$1')"; }
# due: what the invoice still owes, and how many payments its customer has
due() { q "select public.invoice_still_due_cents('$inv') || ' ' || (select count(*) from public.ledger_entries le join public.invoices i on i.member_id = le.member_id where i.id = '$inv' and le.kind = 'credit')"; }
# refused NAME: the contender of that race was refused as already decided
refused() {
  grep -q DKB01 "$scratch/$1-contender" || {
    echo "::error::race $1: the second was not refused as DKB01" >&2; cat "$scratch/$1-contender" >&2; exit 1
  }
}
expect "before: nothing is booked" "$(standing "$line")" "0 0 0"
expect "before: the invoice is due" "$(due)" "10000 0"

wait_marker() {
  local i=0
  while (( i < 100 )); do [[ -e "$1" ]] && return 0; sleep 0.1; ((i+=1)); done
  return 1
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
# holder_failed NAME WHAT: ends the script with what the holder of that race printed, so the cause is read at once
holder_failed() { echo "::error::race $1: the holder $2" >&2; cat "$scratch/$1-holder" >&2; exit 1; }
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
  wait_marker "$scratch/$1-ready" || holder_failed "$1" "did not take its lock"
  PGAPPNAME="entry-race-$1" psql "$url" -X -qAt -v ON_ERROR_STOP=1 -v VERBOSITY=verbose >"$scratch/$1-contender" 2>&1 <<SQL &
begin;
$3
commit;
SQL
  local contender=$!
  wait_lock "entry-race-$1"
  wait "$holder" || holder_failed "$1" "did not commit"
  wait "$contender" || true
  grep -qx 'done' "$scratch/$1-holder" || holder_failed "$1" "did not finish"
}

race once "$(book)" "$(book)"
refused once
expect "once: one entry of the movement" "$(standing "$line")" "1 1890 1"

race booked "$(earn "$income")" "$(give "$income")"
refused booked
expect "booked: the income stands" "$(standing "$income")" "1 10000 1"
expect "booked: the invoice is still due" "$(due)" "10000 0"

race matched "$(give "$given")" "$(earn "$given")"
refused matched
expect "matched: nothing is booked" "$(standing "$given")" "0 0 0"
expect "matched: the invoice is paid once" "$(due)" "0 1"

race back "$(undo)" "$(book)"
grep -qx 'done' "$scratch/back-contender" || {
  echo "::error::race back: the second did not book after the taking back" >&2; cat "$scratch/back-contender" >&2; exit 1
}
expect "back: one entry stands beside the history" "$(standing "$line")" "1 1890 3"
echo "bank line entry race: a movement is booked once, never booked and matched, and booked anew only after it was taken back"
