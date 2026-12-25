#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# One movement of the bank pays invoices of several customers. Of 245.00 two
# customers have 160.00 and 75.00; the last 10.00 are free. Two people who give
# them to two other customers at the same moment both lock the movement: the
# second waits for the first and then reads what is left, never passes beside it.
# A single pgTAP transaction cannot show a race, so each contender is its own
# psql process on CI's disposable database.
#   The first gives the 10.00 to its customer; the second waits and is refused
#   with DKB02. Afterwards the movement carries three payments of 245.00 in all,
#   and the invoice that lost is not paid.
# The business is a live one (environment 'prod'): money of a practice business is
# not what this protects. A holder that never took its lock or a contender that
# never waited fails the script: nothing here can pass empty. Fresh ids per run;
# invoices cannot be deleted, so the cleanup removes what it can and a failure is
# a warning.
set -euo pipefail
url=${1:?usage: bank_line_spread_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
owner=$(uid); ada=$(uid); ben=$(uid); cem=$(uid); dia=$(uid)
ia=$(uid); ib=$(uid); ic=$(uid); id=$(uid)
scratch=$(mktemp -d)
cleanup() {
  local original_status=$?
  if [[ -n "${ws:-}" ]]; then
    psql "$url" -X -q -v ON_ERROR_STOP=1 >/dev/null 2>&1 <<SQL ||
delete from public.workspaces where id = '$ws';
SQL
      echo "::warning::bank line spread race fixture cleanup failed" >&2
  fi
  rm -rf "$scratch"
  exit "$original_status"
}
trap cleanup EXIT
fixture=$(psql "$url" -X -qAt -v ON_ERROR_STOP=1 <<SQL | tail -1
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', u || '@spread-race.test', '', now(), now(), now()
  from unnest(array['$owner','$ada','$ben','$cem','$dia']::uuid[]) u;
begin;
select set_config('request.jwt.claims', '{"sub":"$owner","role":"authenticated","aal":"aal2"}', true);
set local role authenticated;
select public.create_workspace('Spread race', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null) as ws \gset
reset role;
commit;
update public.workspaces
   set environment = 'prod', feature_flags = coalesce(feature_flags, '{}'::jsonb)
       || '{"moneyTab": true, "invoicing": true, "bankImport": true, "standaloneInvoicing": true}'
 where id = :'ws';
delete from public.validation_policies where workspace_id = :'ws';
insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
select :'ws', u, false, false, 'active', '2026-01-01' from unnest(array['$ada','$ben','$cem','$dia']::uuid[]) u;
select id as mo from public.members where workspace_id = :'ws' and user_id = '$owner' \gset
insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency,
                             member_name, workspace_name, issuer_name, signature, kind, source, service_date, due_on)
select x.id, :'ws', m.id, :'mo', x.number, 'Coffee', '[]'::jsonb, x.cents, 'EUR', 'Synthetic customer', 'Spread race',
       'Synthetic owner', 'sig', 'full', 'standalone', '2026-10-01', '2026-10-31'
  from (values ('$ia'::uuid, 'I-A', 16000, '$ada'::uuid), ('$ib'::uuid, 'I-B', 7500, '$ben'::uuid),
               ('$ic'::uuid, 'I-C', 1000, '$cem'::uuid), ('$id'::uuid, 'I-D', 1000, '$dia'::uuid)) x(id, number, cents, who)
  join public.members m on m.workspace_id = :'ws' and m.user_id = x.who;
insert into public.bank_statements (workspace_id, format, account, currency, source_sha256, period_from, period_to)
values (:'ws', 'camt053', 'FR7630006000011234567890189', 'EUR', repeat('a', 64), '2026-10-01', '2026-10-31') returning id as st \gset
insert into public.bank_statement_lines (statement_id, workspace_id, account, position, booking_date, value_date,
                                         amount_cents, currency, transaction_id, reference, line_hash)
values (:'st', :'ws', 'FR7630006000011234567890189', 1, '2026-10-21', '2026-10-21', 24500, 'EUR', 'SPR1', 'SPR1', repeat('b', 64))
returning id as line \gset
begin;
select set_config('request.jwt.claims', '{"sub":"$owner","role":"authenticated","aal":"aal2"}', true);
set local role authenticated;
select public.allocate_bank_line_v1(:'line', '[{"invoice_id": "$ia", "amount_cents": 16000, "due_cents": 16000},
  {"invoice_id": "$ib", "amount_cents": 7500, "due_cents": 7500}]', '', '$(uid)');
reset role;
commit;
\echo :ws :line
SQL
)
read -r ws line <<<"$fixture"
for v in "$ws" "$line"; do
  [[ "$v" =~ ^[0-9a-f-]{36}$ ]] || { echo "::error::fixture incomplete: '$fixture'" >&2; exit 1; }
done
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
as_owner="select set_config('request.jwt.claims', '{\"sub\":\"$owner\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', true); set local role authenticated;"
# last_ten INVOICE: gives the 10.00 left of the movement to that invoice
last_ten() { echo "$as_owner select 'spread' from (select public.allocate_bank_line_v1('$line', '[{\"invoice_id\": \"$1\", \"amount_cents\": 1000, \"due_cents\": 1000}]', '', '$(uid)')) x;"; }
# payments: how many payments the movement carries and what they are together
payments() {
  q "select count(*) || ' ' || sum(le.amount_cents) from public.ledger_entries le
      where le.id = (select payment_ledger_id from public.bank_statement_lines where id = '$line')
         or le.id in (select payment_ledger_id from public.bank_line_receipts where line_id = '$line')"
}
due() { q "select public.invoice_still_due_cents('$1')"; }
expect "before: two payments, 10.00 are free" "$(payments)" "2 23500"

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
  PGAPPNAME="spread-race-$1" psql "$url" -X -qAt -v ON_ERROR_STOP=1 -v VERBOSITY=verbose >"$scratch/$1-contender" 2>&1 <<SQL &
begin;
$3
commit;
SQL
  local contender=$!
  wait_lock "spread-race-$1"
  wait "$holder"
  wait "$contender" || true
  grep -qx spread "$scratch/$1-holder" || { echo "::error::race $1: the holder did not spread" >&2; cat "$scratch/$1-holder" >&2; exit 1; }
}

race last "$(last_ten "$ic")" "$(last_ten "$id")"
grep -q DKB02 "$scratch/last-contender" || {
  echo "::error::the second was not refused as DKB02" >&2; cat "$scratch/last-contender" >&2; exit 1
}
expect "three payments, together the movement" "$(payments)" "3 24500"
expect "the first invoice is paid, the second is not" "$(due "$ic")/$(due "$id")" "0/1000"
echo "bank line spread race: the last 10.00 of a movement go to one customer, and the other is refused after waiting"
