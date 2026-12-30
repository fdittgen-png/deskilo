#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Two tills and the last piece, both paid by card. One mug is on hand; each till is asked before its card, and both cards
# are accepted while the mug is still there. The first till finishes and holds its transaction open; the second WAITS for
# the goods, then gets its receipt too: the mug leaves once, and one missing mug is written down to be counted. A third
# sale asked after that is refused before its card (DKG03). A holder that never took its lock, or a contender that never
# waited, fails the script. Each till is its own psql process on CI's disposable database; the cleanup removes the business.
set -euo pipefail
url=${1:?usage: till_paid_last_piece_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
owner=$(uid)
scratch=$(mktemp -d)
cleanup() {
  local original_status=$?
  if [[ -n "${ws:-}" ]]; then
    psql "$url" -X -q -v ON_ERROR_STOP=1 >/dev/null 2>&1 <<SQL ||
delete from public.workspaces where id = '$ws';
SQL
      echo "::warning::till paid last piece race fixture cleanup failed" >&2
  fi
  rm -rf "$scratch"
  exit "$original_status"
}
trap cleanup EXIT
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
as_owner="select set_config('request.jwt.claims', '{\"sub\":\"$owner\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', true); set local role authenticated;"
fixture=$(psql "$url" -X -qAt -v ON_ERROR_STOP=1 <<SQL | tail -1
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('$owner', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$owner@till-paid-race.test', '', now(), now(), now());
begin;
select set_config('request.jwt.claims', '{"sub":"$owner","role":"authenticated","aal":"aal2"}', true);
set local role authenticated;
select public.create_workspace('Till paid last piece race', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null) as ws \gset
reset role;
commit;
update public.workspaces
   set feature_flags = coalesce(feature_flags, '{}'::jsonb)
         || '{"invoicing": true, "standaloneInvoicing": true, "services": true, "counterReceipts": true, "stockManagement": true}',
       vat_regime = 'vat_registered'
 where id = :'ws';
insert into public.vat_rates (workspace_id, label, percent, category, is_default, group_key)
select :'ws', 'Standard', 20, 'S', true, 'standard'
 where not exists (select 1 from public.vat_rates where workspace_id = :'ws' and is_default);
insert into public.setting_values (scope, workspace_id, key, value)
values ('workspace', :'ws', 'counter.fiscal_obligation', '"none"'::jsonb) on conflict do nothing;
insert into public.services (workspace_id, name, price_cents, active, inventory_unit, tracking, stockable)
values (:'ws', 'Race mug', 2000, true, 'piece', 'none', true) returning id as item \gset
select id as main from public.stock_locations where workspace_id = :'ws' and code = 'MAIN' \gset
select id as supplier from public.stock_locations where workspace_id = :'ws' and kind = 'supplier' \gset
begin;
select set_config('request.jwt.claims', '{"sub":"$owner","role":"authenticated","aal":"aal2"}', true);
set local role authenticated;
select public.stock_move_v1(:'ws', gen_random_uuid(), jsonb_build_array(
  jsonb_build_object('item_id', :'item', 'quantity', 1, 'from', :'supplier', 'to', :'main')), 'receipt');
select public.counter_receipt_draft_v1(:'ws', gen_random_uuid(), null, null, jsonb_build_object('source_ref', 'till-1', 'lines',
  jsonb_build_array(jsonb_build_object('item_id', :'item', 'quantity', '1', 'supply', 'goods')))) as d1 \gset
select public.counter_receipt_draft_v1(:'ws', gen_random_uuid(), null, null, jsonb_build_object('source_ref', 'till-2', 'lines',
  jsonb_build_array(jsonb_build_object('item_id', :'item', 'quantity', '1', 'supply', 'goods')))) as d2 \gset
reset role;
commit;
select :'d1'::jsonb ->> 'receipt_id' as one \gset
select :'d2'::jsonb ->> 'receipt_id' as two \gset
select (:'d1'::jsonb #>> '{totals,gross_minor}') as gross \gset
\echo :ws :item :main :one :two :gross
SQL
)
read -r ws item main one two gross <<<"$fixture"
for v in "$ws" "$item" "$main" "$one" "$two"; do
  [[ "$v" =~ ^[0-9a-f-]{36}$ ]] || { echo "::error::fixture incomplete: '$fixture'" >&2; exit 1; }
done
[[ "$gross" =~ ^[0-9]+$ ]] || { echo "::error::fixture has no total: '$fixture'" >&2; exit 1; }
on_hand() { q "select to_char(coalesce(sum(quantity), 0), 'FM0.000') from public.stock_balances where item_id = '$item' and location_id = '$main'"; }
# the supplier's side of a receipt is negative by design: only the business's own places count
below_zero() {
  q "select count(*) from public.stock_balances b join public.stock_locations l on l.id = b.location_id
      where b.item_id = '$item' and l.kind <> 'supplier' and b.quantity < 0"
}
# what a receipt's sale took from the main store
took() { q "select to_char(coalesce(sum(abs(quantity)), 0), 'FM0.000') from public.stock_movements where counter_receipt_id = '$1' and reason = 'sale'"; }
moved() { q "select count(*) from public.stock_movements where counter_receipt_id = '$1'"; }
numbered() { q "select (number is not null)::text from public.counter_receipts where id = '$1'"; }
expect "the fixture: exactly one mug on hand" "$(on_hand)" "1.000"
# pay RECEIPT: the card is asked for the whole sale and accepted
pay() {
  echo "$as_owner select public.counter_tender_resolve_v1('$ws', '$(uid)',
    (public.counter_tender_request_v1('$ws', '$(uid)', '$1', 'card', $gross) ->> 'tender_id')::uuid, 'accepted', 'race');"
}
# finalize RECEIPT: the sale the card paid
finalize() {
  echo "$as_owner select 'sold ' || (public.counter_receipt_finalize_v1('$ws', '$(uid)', '$1', 1, '[]'::jsonb) ->> 'number');"
}
short() { q "select coalesce(string_agg(trim_scale(quantity)::text || ' ' || reason, ','), '-') from public.counter_goods_short where receipt_id = '$1'"; }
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

for receipt in "$one" "$two"; do
  psql "$url" -X -qAt -v ON_ERROR_STOP=1 >/dev/null <<SQL
begin;
$(pay "$receipt")
commit;
SQL
done
psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/holder" 2>&1 <<SQL &
begin;
$(finalize "$one")
reset role;
\! touch '$scratch/ready'
select pg_sleep(5);
commit;
SQL
holder=$!
wait_marker "$scratch/ready"
PGAPPNAME="till-paid-last-piece-race" psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/contender" 2>&1 <<SQL &
begin;
$(finalize "$two")
commit;
SQL
contender=$!
wait_lock "till-paid-last-piece-race"
wait "$holder" || { echo "::error::the first till's paid sale failed" >&2; cat "$scratch/holder" >&2; exit 1; }
wait "$contender" || { echo "::error::the second till's paid sale failed" >&2; cat "$scratch/contender" >&2; exit 1; }
expect "both paid sales have their receipt" "$(numbered "$one")/$(numbered "$two")" "true/true"
expect "the mug left once" "$(took "$one")/$(took "$two")" "1.000/0.000"
expect "one missing mug is written down, on the second receipt" "$(short "$one")/$(short "$two")" "-/1 not_enough"
expect "nothing is left, and no place is below zero" "$(on_hand)/$(below_zero)" "0.000/0"
three=$(psql "$url" -X -qAt -v ON_ERROR_STOP=1 <<SQL | tail -1
begin;
$as_owner
select public.counter_receipt_draft_v1('$ws', '$(uid)', null, null, jsonb_build_object('source_ref', 'till-3', 'lines',
  jsonb_build_array(jsonb_build_object('item_id', '$item', 'quantity', '1', 'supply', 'goods')))) ->> 'receipt_id';
commit;
SQL
)
if psql "$url" -X -qAt -v ON_ERROR_STOP=1 -v VERBOSITY=verbose >"$scratch/third" 2>&1 <<SQL
begin;
$(pay "$three")
commit;
SQL
then
  echo "::error::a third card was asked for a mug nobody has" >&2; exit 1
fi
grep -q "DKG03" "$scratch/third" || { echo "::error::the third sale was not refused DKG03 before its card" >&2; cat "$scratch/third" >&2; exit 1; }
echo "till paid last piece race: both paid sales got their receipt, one missing piece is written down, the next card is not asked"
