#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Money of an order and its deposit invoices when two people act at the same moment. One pgTAP transaction cannot show
# it, so each contender is its own psql process on CI's disposable database. The order's row is the first lock of all:
#   (a) two payments that together pass the total: the second waits, then is refused with what is left (DKC18);
#   (b) a payment being confirmed against the final invoice: the invoice waits, then takes the new deposit off;
#   (c) a payment being taken back against the final invoice: the invoice waits, then leaves the credited deposit out;
#   (d) a payment being confirmed against another one of the order being taken back: the second waits, then both stand.
# Fresh ids per run and the business named by it; issued invoices cannot be deleted, so its rows stay.
set -euo pipefail
url=${1:?usage: order_deposit_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
RUN="$$"
ws=$(uid); owner=$(uid); second=$(uid); rate=$(uid)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
psql "$url" -X -q -v ON_ERROR_STOP=1 <<SQL
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', u || '-$RUN@deposit-race.test', '', now(), now(), now()
  from unnest(array['$owner','$second']::uuid[]) u;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, role_permissions)
values ('$ws', 'Deposit race $RUN', 'FR', 'EUR', 'Europe/Paris', '$owner', 'prod',
        '{"invoicing": true, "bankImport": true, "invoiceCreditNotes": true, "standaloneInvoicing": true, "billingCustomers": true, "salesOrders": true}', 'vat_registered', 'FR40303265045',
        '30326504500014', '4 avenue de Castelnau', 'Pezenas', '34120', '4 avenue de Castelnau, 34120 Pezenas', '{"admin": ["viewFinances"]}');
update public.workspaces set vat_regime_confirmed_at = now() where id = '$ws' and vat_regime_confirmed_at is null;
insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
values ('$ws', '$owner', true, true, 'active', '2026-01-01'), ('$ws', '$second', false, true, 'active', '2026-01-01');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values ('$rate', '$ws', 'Normal 20 %', 20, 'S', true, true, '2000-01-01');
delete from public.validation_policies where workspace_id = '$ws';
SQL
# the words that make the rest of a transaction the one of a person
as() { echo "select set_config('request.jwt.claims', '{\"sub\":\"$1\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', true); set local role authenticated;"; }
# one statement as a person, in a transaction of its own; its last line is the answer
run() {
  psql "$url" -X -qAt -v ON_ERROR_STOP=1 <<SQL | tail -1
begin;
$(as "$1")
$2;
commit;
SQL
}
customer() {
  run "$owner" "select public.billing_customer_create_v1('$ws', '{\"company\": \"$1\", \"street\": \"1 rue du Port\", \"postal_code\": \"34120\", \"city\": \"Pezenas\", \"country_code\": \"FR\", \"vat_id\": \"FR12345678901\"}'::jsonb, 'business')"
}
buyer=$(customer 'Atelier Lumi'); other=$(customer 'Hanna Weiss')
# a confirmed order of 100.00; answers its id
order() {
  local id
  id=$(run "$owner" "select public.save_customer_order_draft_v1('$ws', null, null, '$buyer', null, null, 'PO', '', '[{\"description\": \"Work\", \"quantity\": \"1\", \"unit_price\": \"100\", \"basis\": \"gross\", \"supply\": \"general\", \"base_quantity\": \"1\", \"vat_rate_id\": \"$rate\", \"unit\": {\"code\": \"piece\", \"label\": \"pc\", \"un_ece_code\": \"C62\"}}]'::jsonb)::jsonb ->> 'order_id'")
  run "$owner" "select public.confirm_customer_order_v1('$ws', '$id', 1, 1)" >/dev/null
  echo "$id"
}
pay_sql() { echo "select public.record_order_payment_v1('$ws', '$1', $2, 'bank_transfer', null, 'Deposit', '$(uid)')"; }
accept_sql() { echo "select public.respond_to_event('$1', true)"; }
credit_of() { q "select id from public.ledger_entries where event_id = '$1' and kind = 'credit' and category = 'payment'"; }
# the final invoice of an order, previewed and issued under one lock of the order
final_sql() {
  local day
  # the day of the business is read beforehand: a person of the app may not call that function
  day=$(q "select public.workspace_today('$ws')")
  cat <<SQL
do \$final\$ declare v jsonb; begin
  v := public.prepare_order_invoice_v1('$ws', '$1', '$day', '$day'::date + 30)::jsonb;
  perform public.invoice_customer_order_v1('$ws', '$1', (v ->> 'draft_revision')::int, '$(uid)', v ->> 'review_digest');
end \$final\$
SQL
}
final_total() { q "select v.total_cents from public.customer_order_invoicings i join public.invoices v on v.id = i.invoice_id where i.order_id = '$1'"; }
# race NAME PERSON SQL PERSON SQL: the first is held open until the second waits on a lock; answers are in the scratch folder
race() {
  local name=$1 holder contender i=0 waits=0
  psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/$name-first" 2>&1 <<SQL &
begin;
$(as "$2")
$3;
reset role;
\! touch '$scratch/$name-ready'
select pg_sleep(4);
commit;
SQL
  holder=$!
  while [[ ! -e "$scratch/$name-ready" ]] && (( i < 100 )); do sleep 0.1; ((i+=1)); done
  [[ -e "$scratch/$name-ready" ]] || { cat "$scratch/$name-first"; echo "::error::$name: the first did not take its lock"; exit 1; }
  PGAPPNAME="deposit-race-$name" psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/$name-second" 2>&1 <<SQL &
begin;
$(as "$4")
$5;
commit;
SQL
  contender=$!
  i=0
  while (( i < 30 )); do
    waits=$(q "select count(*) from pg_stat_activity where application_name = 'deposit-race-$name' and wait_event_type = 'Lock'")
    [[ "$waits" != 0 ]] && break
    sleep 0.1; ((i+=1))
  done
  wait "$holder" || { cat "$scratch/$name-first"; echo "::error::$name: the first failed"; exit 1; }
  wait "$contender" && second_ok=yes || second_ok=no
  [[ "$waits" != 0 ]] || { cat "$scratch/$name-second"; echo "::error::$name: the second did not wait"; exit 1; }
}

o=$(order)
race a "$owner" "$(pay_sql "$o" 6000)" "$owner" "$(pay_sql "$o" 6000)"
expect 'a: the second payment is refused' "$second_ok" no
grep -q 'the payments of an order do not pass its total' "$scratch/a-second"
expect 'a: one payment is recorded' "$(q "select count(*) from public.customer_order_payments where order_id = '$o'")" 1

o=$(order); e=$(run "$owner" "$(pay_sql "$o" 4000)")
race b "$second" "$(accept_sql "$e")" "$owner" "$(final_sql "$o")"
expect 'b: the final invoice is issued' "$second_ok" yes
expect 'b: it takes the deposit off' "$(final_total "$o")" 6000

o=$(order); e=$(run "$owner" "$(pay_sql "$o" 4000)"); run "$second" "$(accept_sql "$e")" >/dev/null
race c "$owner" "select public.move_payment_credit_v1('$(credit_of "$e")', '$other', 'wrong customer', '$(uid)')" "$owner" "$(final_sql "$o")"
expect 'c: the final invoice is issued' "$second_ok" yes
expect 'c: it leaves the credited deposit out' "$(final_total "$o")" 10000

o=$(order); e=$(run "$owner" "$(pay_sql "$o" 4000)"); run "$second" "$(accept_sql "$e")" >/dev/null
e2=$(run "$owner" "$(pay_sql "$o" 3000)")
race d "$second" "$(accept_sql "$e2")" "$owner" "select public.move_payment_credit_v1('$(credit_of "$e")', '$other', 'wrong customer', '$(uid)')"
expect 'd: the payment is taken back' "$second_ok" yes
expect 'd: only the deposit of the confirmed payment stands' "$(q "select sum(s.amount_minor) from public.customer_orders o cross join lateral public.order_deposits_standing(o.id, null) s where o.id = '$o'")" 3000
echo "order deposit races: green"
