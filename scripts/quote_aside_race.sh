#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# An accepted quote that is set aside while somebody makes an order or a service from it. One pgTAP transaction cannot show
# it, so each contender is its own psql process on CI's disposable database. The quote's row is the lock they share:
#   (a) the order first: setting aside waits, then is refused and names the order (DKQ26);
#   (b) setting aside first: the order waits, then is refused (DKQ03), and none is made;
#   (c) a service first: setting aside waits, then is refused and names the service.
# Fresh ids per run and the business named by it; its rows stay.
set -euo pipefail
url=${1:?usage: quote_aside_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
RUN="$$"
ws=$(uid); owner=$(uid); second=$(uid); rate=$(uid)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
psql "$url" -X -q -v ON_ERROR_STOP=1 <<SQL
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', u || '-$RUN@aside-race.test', '', now(), now(), now()
  from unnest(array['$owner','$second']::uuid[]) u;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, role_permissions)
values ('$ws', 'Aside race $RUN', 'FR', 'EUR', 'Europe/Paris', '$owner', 'prod',
        '{"invoicing": true, "bankImport": true, "invoiceCreditNotes": true, "standaloneInvoicing": true, "billingCustomers": true, "customerQuotes": true, "salesOrders": true, "serviceFulfilment": true}', 'vat_registered', 'FR40303265045',
        '30326504500014', '4 avenue de Castelnau', 'Pezenas', '34120', '4 avenue de Castelnau, 34120 Pezenas', '{"admin": ["issueInvoices", "viewFinances"]}');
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
buyer=$(customer 'Atelier Lumi')
# an accepted quote of 100.00; answers its id
quote() {
  local id
  id=$(run "$owner" "select public.save_customer_quote_draft_v1('$ws', null, null, '$buyer', null, null, 'PO', '', '', '[{\"description\": \"Work\", \"quantity\": \"1\", \"unit_price\": \"100\", \"basis\": \"gross\", \"supply\": \"general\", \"base_quantity\": \"1\", \"vat_rate_id\": \"$rate\", \"unit\": {\"code\": \"piece\", \"label\": \"pc\", \"un_ece_code\": \"C62\"}}]'::jsonb)::jsonb ->> 'quote_id'")
  run "$owner" "select public.send_customer_quote_v1('$ws', '$id', 1, 1)" >/dev/null
  run "$owner" "select public.record_customer_quote_decision_v1('$ws', '$id', 1, 'accepted', '$day', 'email', 'mail')" >/dev/null
  echo "$id"
}
# the day of the business is read beforehand: a person of the app may not call that function
day=$(q "select public.workspace_today('$ws')")
aside_sql() { echo "select public.set_aside_customer_quote_v1('$ws', '$1', 'It came to nothing')"; }
order_sql() { echo "select public.create_order_from_quote_v1('$ws', '$1')"; }
status_of() { q "select status from public.customer_quotes where id = '$1'"; }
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
  PGAPPNAME="aside-race-$name" psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/$name-second" 2>&1 <<SQL &
begin;
$(as "$4")
$5;
commit;
SQL
  contender=$!
  i=0
  while (( i < 30 )); do
    waits=$(q "select count(*) from pg_stat_activity where application_name = 'aside-race-$name' and wait_event_type = 'Lock'")
    [[ "$waits" != 0 ]] && break
    sleep 0.1; ((i+=1))
  done
  wait "$holder" || { cat "$scratch/$name-first"; echo "::error::$name: the first failed"; exit 1; }
  wait "$contender" && second_ok=yes || second_ok=no
  [[ "$waits" != 0 ]] || { cat "$scratch/$name-second"; echo "::error::$name: the second did not wait"; exit 1; }
}

k=$(quote)
race a "$owner" "$(order_sql "$k")" "$second" "$(aside_sql "$k")"
expect 'a: setting aside is refused' "$second_ok" no
grep -q '"reason": "order"' "$scratch/a-second"
expect 'a: the quote stays accepted' "$(status_of "$k")" accepted

k=$(quote)
race b "$owner" "$(aside_sql "$k")" "$second" "$(order_sql "$k")"
expect 'b: the order is refused' "$second_ok" no
expect 'b: the quote is set aside' "$(status_of "$k")" cancelled
expect 'b: no order was made' "$(q "select count(*) from public.customer_orders where origin_quote_id = '$k'")" 0

k=$(quote)
line=$(q "select l #>> '{commercial,line_id}' from public.customer_quote_revisions r, jsonb_array_elements(r.frozen -> 'lines') l where r.quote_id = '$k'")
race c "$owner" "select public.open_service_fulfilment_v1('$ws', '$(uid)', jsonb_build_object('kind', 'quote', 'id', '$k', 'line_id', '$line'))" "$second" "$(aside_sql "$k")"
expect 'c: setting aside is refused' "$second_ok" no
grep -q '"reason": "service"' "$scratch/c-second"
echo "quote aside races: green"
