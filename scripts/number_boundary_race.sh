#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Two sessions at the number 9,999: each gets a number of its own, and the next one has a digit more. One pgTAP transaction
# cannot show it, so each contender is its own psql process on a disposable database. The second begins its transaction FIRST
# and asks for its number while the first still holds the series, so its document has the earlier time and the later number.
#   (I) two invoices at once: F-9999 and F-10000, each found by its whole number;
#   (A) the answer of an invoice is lost and the same request is sent again, while the first is still at work and afterwards:
#       the same number, and no further invoice;
#   (B) another business uses the same prefix: it waits for nobody, and has an F-10000 too;
#   (P) two invoices at once after the turn of the period: the new period begins at 1, still filled up to four digits;
#   (T) two tills sell at once: the close of the day and its entry in the books name T-9999 first and T-10000 last.
# pgTAP 1570 holds the same one after the other. Fresh ids per run and the businesses named by it; invoices cannot be
# deleted, so its rows stay.
set -euo pipefail
url=${1:?usage: number_boundary_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
RUN="$$"
ws=$(uid); other=$(uid); owner=$(uid); customer=$(uid); other_customer=$(uid)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
as_owner="select set_config('request.jwt.claims', '{\"sub\":\"$owner\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', true); set local role authenticated;"
psql "$url" -X -q -v ON_ERROR_STOP=1 <<SQL
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('$owner', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$owner@number-boundary.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, vat_id, legal_id, street, city, postal_code, feature_flags)
select w, 'Number boundary $RUN', 'FR', 'EUR', 'Europe/Paris', '$owner', 'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
       '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true}'
  from unnest(array['$ws', '$other']::uuid[]) w;
update public.workspaces set vat_regime_confirmed_at = now() where id in ('$ws', '$other');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  ('$customer', '$ws', '$owner', true, true, 'active'), ('$other_customer', '$other', '$owner', true, true, 'active');
insert into public.vat_rates (workspace_id, label, percent, category, is_default, group_key)
select w, 'Standard', 20, 'S', true, 'standard' from unnest(array['$ws', '$other']::uuid[]) w;
-- a French till needs its journal unless the owner declares that no register is required
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', '$ws', 'counter.fiscal_obligation', '"none"'::jsonb);
update public.profiles set display_name = 'Synthetic Customer', street = '2 rue du Test', postal_code = '34120', city = 'Pézenas', country_code = 'FR' where id = '$owner';
SQL
today=$(q "select public.workspace_today('$ws')")
# series BUSINESS JOURNAL PREFIX DATE_PART RESET PERIOD NEXT
series() {
  q "insert into public.number_sequences (workspace_id, journal, prefix, date_part, digits, reset, period_key, next_value) values ('$1', '$2', '$3', '$4', 4, '$5', '$6', $7)
     on conflict (workspace_id, journal) do update set prefix = excluded.prefix, date_part = excluded.date_part, digits = excluded.digits, reset = excluded.reset,
       period_key = excluded.period_key, next_value = excluded.next_value"
}
# act SQL: a statement of the owner; its answer
act() { q "begin; $as_owner $1; commit;" | tail -1; }
# draft BUSINESS CUSTOMER: an invoice ready to be issued; its id
draft() {
  act "select public.save_standalone_invoice_draft_v1('$1', null, null, '$2', '$today', '$today'::date + 30, '', '',
    '[{\"description\": \"Consulting\", \"quantity\": \"1\", \"unit_price\": \"100\", \"basis\": \"net\", \"supply\": \"general\", \"base_quantity\": \"1\",
       \"unit\": {\"code\": \"hour\", \"label\": \"h\", \"un_ece_code\": \"HUR\"}}]'::jsonb) ->> 'draft_id'"
}
# issue BUSINESS DRAFT REQUEST: the statement that issues it, and answers its number and whether it was issued before
issue() { echo "select 'got ' || (x ->> 'number') || case when (x ->> 'replayed')::boolean then ' again' else '' end from (select public.issue_standalone_invoice_v1('$1', '$2', 1, '$3') x) a"; }
# the invoices of BUSINESS, in the order of their numbers
invoices() { q "select coalesce(string_agg(number, ' ' order by public.document_number_key(number) collate \"C\"), 'none') from public.invoices where workspace_id = '$1'"; }
# what a contender was told: its line that begins with 'got'
told() { sed -n 's/^got //p' "$scratch/$1"; }
# until_there FILE WHAT: waits until the file is there, and fails the script when it never comes
until_there() {
  local i=0
  while (( i < 200 )); do [[ -e "$1" ]] && return 0; sleep 0.1; ((i+=1)); done
  cat "$scratch"/*-first "$scratch"/*-second >&2 2>/dev/null || true
  echo "::error::$2" >&2; return 1
}
# race NAME FIRST SECOND: the second begins, the first acts and keeps its transaction open, the second acts and must be seen
# waiting on a lock; then the first ends, and the second goes on.
race() {
  local name=$1 first second i=0
  PGAPPNAME="number-boundary-$name" psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/$name-second" 2>&1 <<SQL &
begin;
select now();
\! touch '$scratch/$name-began'; for i in \$(seq 200); do [ -e '$scratch/$name-held' ] && break; sleep 0.1; done
$as_owner
$3;
commit;
SQL
  second=$!
  until_there "$scratch/$name-began" "$name: the second did not begin"
  psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/$name-first" 2>&1 <<SQL &
begin;
$as_owner
$2;
\! touch '$scratch/$name-held'; for i in \$(seq 200); do [ -e '$scratch/$name-go' ] && break; sleep 0.1; done
commit;
SQL
  first=$!
  until_there "$scratch/$name-held" "$name: the first did not go through"
  while (( i < 100 )) && [[ $(q "select count(*) from pg_stat_activity where application_name = 'number-boundary-$name' and wait_event_type = 'Lock'") == 0 ]]; do sleep 0.1; ((i+=1)); done
  [[ -n "${4:-}" ]] && "$4"
  touch "$scratch/$name-go"
  wait "$first" || { cat "$scratch/$name-first" >&2; echo "::error::$name: the first failed" >&2; exit 1; }
  wait "$second" || { cat "$scratch/$name-second" >&2; echo "::error::$name: the second failed" >&2; exit 1; }
  (( i < 100 )) || { echo "::error::$name: the second did not wait for the first" >&2; exit 1; }
}

# ── (I) two invoices at once, (B) and another business meanwhile ──
series "$ws" invoice F- none never '' 9999
series "$other" invoice F- none never '' 10000
theirs=$(draft "$other" "$other_customer")
# answers at once, while both sessions of the first business hold or want its series
elsewhere() { q "begin; set local lock_timeout = '1s'; $as_owner $(issue "$other" "$theirs" "$(uid)"); commit;" >"$scratch/elsewhere"; }
race invoices "$(issue "$ws" "$(draft "$ws" "$customer")" "$(uid)")" "$(issue "$ws" "$(draft "$ws" "$customer")" "$(uid)")" elsewhere
expect 'I: the first has the last number of four digits' "$(told invoices-first)" F-9999
expect 'I: the second has the next one, whole' "$(told invoices-second)" F-10000
expect 'I: two invoices, two numbers' "$(invoices "$ws")" 'F-9999 F-10000'
expect 'I: F-10000 is one invoice, and F-1000 none' "$(q "select count(*) filter (where number = 'F-10000') || ' ' || count(*) filter (where number = 'F-1000') from public.invoices where workspace_id = '$ws'")" '1 0'
expect 'B: another business with the same prefix did not wait' "$(told elsewhere), $(invoices "$other")" 'F-10000, F-10000'

# ── (A) the answer is lost, and the request sent again ──
request=$(uid); asked=$(issue "$ws" "$(draft "$ws" "$customer")" "$request")
race again "$asked" "$asked"
expect 'A: both are told the same number' "$(told again-first), $(told again-second)" 'F-10001, F-10001 again'
expect 'A: and so is who asks later' "$(act "$asked")" 'got F-10001 again'
expect 'A: no further invoice' "$(invoices "$ws")" 'F-9999 F-10000 F-10001'

# ── (P) two invoices at once after the turn of the period ──
year=${today%%-*}
series "$ws" invoice P- year yearly "$((year - 1))" 10000
race period "$(issue "$ws" "$(draft "$ws" "$customer")" "$(uid)")" "$(issue "$ws" "$(draft "$ws" "$customer")" "$(uid)")"
expect 'P: the new period begins at 1' "$(told period-first) $(told period-second)" "P-$year-0001 P-$year-0002"

# ── (T) two tills sell at once ──
series "$ws" receipt T- none never '' 9999
till() { act "select public.counter_till_save_v1('$ws', '$(uid)', null, '$1', null, true) ->> 'till_id'"; }
opened() { act "select public.counter_session_open_v1('$ws', '$(uid)', '$1', 0, null) ->> 'session_id'"; }
# sale TILL REFERENCE: a sale of 1.00, ready to be paid; its id
sale() {
  act "select public.counter_receipt_draft_v1('$ws', '$(uid)', null, null, '{\"till_id\": \"$1\", \"source_ref\": \"$2\", \"lines\": [{\"description\": \"Item\", \"quantity\": \"1\",
    \"unit_price\": \"1\", \"supply\": \"general\", \"unit\": {\"code\": \"unit\", \"label\": \"unit\", \"un_ece_code\": \"C62\"}}]}'::jsonb) ->> 'receipt_id'"
}
paid() { echo "select 'got ' || (public.counter_receipt_finalize_v1('$ws', '$(uid)', '$1', 1, '[{\"kind\": \"cash\", \"amount_minor\": 100}]'::jsonb) ->> 'number')"; }
front=$(till Front); back=$(till Back)
front_session=$(opened "$front"); back_session=$(opened "$back")
race tills "$(paid "$(sale "$front" front-1)")" "$(paid "$(sale "$back" back-1)")"
expect 'T: two sales, two numbers' "$(told tills-first) $(told tills-second)" 'T-9999 T-10000'
expect 'T: the later number has the earlier time' "$(q "select string_agg(number, ' ' order by finalized_at) from public.counter_receipts where workspace_id = '$ws' and state = 'finalized'")" 'T-10000 T-9999'
for session in "$front_session" "$back_session"; do
  act "select public.counter_session_close_v1('$ws', '$(uid)', '$session', 100, null, null, 0) ->> 'state'" >/dev/null
done
named="jsonb_build_object('first', 'T-9999', 'last', 'T-10000', 'count', 2)"
expect 'T: the close of the day names the first and the last' \
  "$(act "select public.counter_day_close_v1('$ws', '$(uid)', null, '$today') #> '{report,receipts}' = $named")" t
expect 'T: and so does its entry in the books' \
  "$(q "select bool_and(e -> 'receipts' = $named) from (select public.till_postings('$ws', null, '$today', '$today', 'FR', 'Europe/Paris', 'EUR', true, '{}') b) p,
          jsonb_array_elements((b -> 'entries') || (b -> 'unissued')) e where e ->> 'kind' = 'till_day'")" t
echo "number boundary race: two invoices, one request sent twice, a new period and two tills, each by two sessions at once from number 9999 on"
