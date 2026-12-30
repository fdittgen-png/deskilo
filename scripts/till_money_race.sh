#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Two sessions at once on the money of the till, against a real server: two movements for one deposit, two movements for the
# card takings of one day, and one paid-out settled twice. The first holds its lock, the second waits and is refused. Usage as scripts/supplier_refund_race.sh.
set -euo pipefail
url=${1:?usage: till_money_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
owner=$(uid)
scratch=$(mktemp -d)
cleanup() {
  local original_status=$?
  if [[ -n "${ws:-}" ]]; then
    psql "$url" -X -q -v ON_ERROR_STOP=1 >/dev/null 2>&1 <<SQL ||
delete from public.workspaces where id = '$ws';
SQL
      echo "::warning::till money race fixture cleanup failed" >&2
  fi
  rm -rf "$scratch"
  exit "$original_status"
}
trap cleanup EXIT
fixture=$(psql "$url" -X -qAt -v ON_ERROR_STOP=1 <<SQL | tail -1
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('$owner', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$owner@till-race.test', '', now(), now(), now());
begin;
select set_config('request.jwt.claims', '{"sub":"$owner","role":"authenticated","aal":"aal2"}', true);
set local role authenticated;
select public.create_workspace('Till race', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null) as ws \gset
reset role;
commit;
update public.workspaces
   set feature_flags = coalesce(feature_flags, '{}'::jsonb) || '{"services": true, "supplyExpenses": true, "purchases": true, "bankImport": true, "counterReceipts": true, "counterTillSessions": true}'
 where id = :'ws';
-- a French till needs its journal unless the owner declares that no register is required
insert into public.setting_values (scope, workspace_id, key, value)
values ('workspace', :'ws', 'counter.fiscal_obligation', '"none"'::jsonb) on conflict do nothing;
select id as me from public.members where workspace_id = :'ws' and user_id = '$owner' \gset
insert into public.suppliers (workspace_id, supplier_number, name, status, country_code)
values (:'ws', '9001', 'Atelier Plume', 'active', 'FR') returning id as sup \gset
insert into public.purchase_documents (workspace_id, kind, state, currency, supplier_id, original_reference, original_date, submitter_member_id, decided_by_member_id, payer_kind)
values (:'ws', 'bill', 'approved', 'EUR', :'sup', 'BILL', current_date - 9, :'me', :'me', 'unpaid') returning id as bill \gset
insert into public.purchase_obligations (workspace_id, purchase_id, creditor_kind, creditor_supplier_id, amount_cents, currency)
values (:'ws', :'bill', 'supplier', :'sup', 9000, 'EUR');
insert into public.counter_tills (workspace_id, name) values (:'ws', 'Front') returning id as till \gset
insert into public.counter_day_closes (workspace_id, site_key, business_date, number, report) values (:'ws', 'all', current_date - 2, 'Z1', '{}') returning id as close \gset
insert into public.counter_till_sessions (workspace_id, till_id, float_minor, day_close_id, difference_minor, banked_minor, state, closed_at, counted_minor, expected_minor)
values (:'ws', :'till', 0, :'close', 0, 9759, 'closed', now(), 9759, 9759) returning id as session \gset
insert into public.counter_cash_entries (workspace_id, session_id, kind, amount_minor, reason, purchase_document_id, recorded_by_member_id, request_id)
values (:'ws', :'session', 'paid_out', 3500, 'expense', :'bill', :'me', gen_random_uuid()) returning id as entry \gset
insert into public.bank_statements (workspace_id, format, account, currency, source_sha256, period_from, period_to)
values (:'ws', 'camt053', 'FR7630006000011234567890189', 'EUR', repeat('5', 64), current_date - 9, current_date) returning id as st \gset
insert into public.bank_statement_lines (statement_id, workspace_id, account, position, booking_date, value_date, amount_cents, currency, transaction_id, line_hash)
select :'st', :'ws', 'FR7630006000011234567890189', n, current_date - 1, current_date - 1, 9759, 'EUR', 'T' || n, repeat(n::text, 64) from generate_series(1, 2) n;
insert into public.bank_statement_lines (statement_id, workspace_id, account, position, booking_date, value_date, amount_cents, currency, transaction_id, line_hash)
select :'st', :'ws', 'FR7630006000011234567890189', n, current_date - 1, current_date - 1, 4200, 'EUR', 'T' || n, repeat(n::text, 64) from generate_series(3, 4) n;
insert into public.counter_receipts (workspace_id, state, kind, currency, number, frozen, total_minor, tax_minor, operation_id, finalized_at, till_session_id)
values (:'ws', 'finalized', 'sale', 'EUR', 'R1', '{}', 4200, 700, (select o.id from public.counter_country_operations o order by o.id limit 1), now() - make_interval(days => 2), :'session') returning id as receipt \gset
insert into public.counter_tenders (workspace_id, receipt_id, part, kind, amount_minor, provider_key, state, request_id)
values (:'ws', :'receipt', 1, 'card', 4200, 'T-1', 'accepted', gen_random_uuid());
select id as c1 from public.bank_statement_lines where statement_id = :'st' and position = 3 \gset
select id as c2 from public.bank_statement_lines where statement_id = :'st' and position = 4 \gset
select id as l1 from public.bank_statement_lines where statement_id = :'st' and position = 1 \gset
select id as l2 from public.bank_statement_lines where statement_id = :'st' and position = 2 \gset
\echo :ws :session :entry :l1 :l2 :c1 :c2
SQL
)
read -r ws session entry l1 l2 c1 c2 <<<"$fixture"
for v in "$ws" "$session" "$entry" "$l1" "$l2" "$c1" "$c2"; do
  [[ "$v" =~ ^[0-9a-f-]{36}$ ]] || { echo "::error::fixture incomplete: '$fixture'" >&2; exit 1; }
done
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
as_owner="select set_config('request.jwt.claims', '{\"sub\":\"$owner\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', true); set local role authenticated;"
# deposit LINE: that movement matched to the one deposit
deposit() { echo "$as_owner select 'used' from (select public.match_bank_line_till_deposit_v1('$1', '$session', '$(uid)')) x;"; }
# The day as both people see it, before either of them writes
card_day=$(q "select public.till_cards_open('$ws')")
# cards LINE: that movement matched to the card takings of the one day
cards() { echo "$as_owner select 'used' from (select public.match_bank_line_till_cards_v1('$1', '$card_day', null, false, '$(uid)')) x;"; }
# settle: the paid-out recorded for its bill
settle() { echo "$as_owner select 'used' from (select public.till_bill_settle_v1('$entry', '$(uid)')) x;"; }
# until_done MESSAGE COMMAND...: waits for the command to succeed, and fails the script when it never does
until_done() {
  local name=$1 i=0
  shift
  while (( i < 100 )); do "$@" && return 0; sleep 0.1; ((i+=1)); done
  echo "::error::$name" >&2
  return 1
}
waits() { [[ $(q "select count(*) from pg_stat_activity where application_name = 'till-money-race' and wait_event_type = 'Lock'") != 0 ]]; }

# race FIRST SECOND REFUSAL: the first holds its transaction open until the second waits on a lock; the second is refused
race() {
  local holder contender
  rm -f "$scratch/ready"
  psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/holder" 2>&1 <<SQL &
begin;
$1
reset role;
\! touch '$scratch/ready'
select pg_sleep(4);
commit;
SQL
  holder=$!
  until_done 'the holder did not take its lock' test -e "$scratch/ready"
  PGAPPNAME=till-money-race psql "$url" -X -qAt -v ON_ERROR_STOP=1 -v VERBOSITY=verbose >"$scratch/contender" 2>&1 <<SQL &
begin;
$2
commit;
SQL
  contender=$!
  until_done 'the contender did not wait on a lock' waits
  wait "$holder"
  wait "$contender" || true
  grep -qx used "$scratch/holder" || { echo "::error::the first session did not get the money" >&2; cat "$scratch/holder" >&2; exit 1; }
  grep -q "$3" "$scratch/contender" || { echo "::error::the second session was not refused with $3" >&2; cat "$scratch/contender" >&2; exit 1; }
}

race "$(deposit "$l1")" "$(deposit "$l2")" nothing_left
expect "the deposit is answered once" "$(q "select count(*) || '/' || public.till_deposit_left('$session') from public.till_deposit_matches where session_id = '$session'")" "1/0"
race "$(cards "$c1")" "$(cards "$c2")" changed
expect "the card takings are paid once" "$(q "select count(*) || '/' || sum(amount_cents) from public.till_card_matches where workspace_id = '$ws'")" "1/4200"
race "$(settle)" "$(settle)" already_recorded
expect "the bill is paid once" "$(q "select count(*) || '/' || sum(p.amount_cents) from public.till_bill_payments b join public.outgoing_payments p on p.id = b.outgoing_payment_id where b.cash_entry_id = '$entry'")" "1/3500"
echo "till money race: a deposit, the card takings of a day and a paid-out used by two sessions at once are used exactly once"
