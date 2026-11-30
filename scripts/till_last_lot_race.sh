#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# #4436 (leaf 4; 0947) -- two tills sell the last lots of one lot-tracked item at the same moment. The business holds 3
# jars of honey in two lots (SUP-A 2, the first to expire; SUP-B 1) and each till rings up all 3 without naming a lot.
# The holder finalizes its sale and keeps its transaction open; the contender finalizes the other and WAITS (the finalize
# locks the goods items before it plans their lots), then plans from what the first left and is refused DKG03
# ("reason": "not_enough"). Exactly one sale took the last lots, both of them, each once; the refused sale stays a draft
# and moved nothing; no lot and no place is below zero. A holder that never took its lock, or a contender that never
# waited, fails the script: nothing here can pass empty. A single pgTAP transaction cannot show a race, so each till is
# its own psql process on CI's disposable database. Fresh ids per run; the cleanup removes the business.
set -euo pipefail
url=${1:?usage: till_last_lot_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
owner=$(uid)
scratch=$(mktemp -d)
cleanup() {
  local original_status=$?
  if [[ -n "${ws:-}" ]]; then
    psql "$url" -X -q -v ON_ERROR_STOP=1 >/dev/null 2>&1 <<SQL ||
delete from public.workspaces where id = '$ws';
SQL
      echo "::warning::till last lot race fixture cleanup failed" >&2
  fi
  rm -rf "$scratch"
  exit "$original_status"
}
trap cleanup EXIT
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
as_owner="select set_config('request.jwt.claims', '{\"sub\":\"$owner\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', true); set local role authenticated;"
fixture=$(psql "$url" -X -qAt -v ON_ERROR_STOP=1 <<SQL | tail -1
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('$owner', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$owner@till-race.test', '', now(), now(), now());
begin;
select set_config('request.jwt.claims', '{"sub":"$owner","role":"authenticated","aal":"aal2"}', true);
set local role authenticated;
select public.create_workspace('Till last lot race', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null) as ws \gset
reset role;
commit;
update public.workspaces
   set feature_flags = coalesce(feature_flags, '{}'::jsonb)
         || '{"invoicing": true, "standaloneInvoicing": true, "services": true, "counterReceipts": true, "stockManagement": true, "stockLots": true}',
       vat_regime = 'vat_registered'
 where id = :'ws';
insert into public.vat_rates (workspace_id, label, percent, category, is_default, group_key)
select :'ws', 'Standard', 20, 'S', true, 'standard'
 where not exists (select 1 from public.vat_rates where workspace_id = :'ws' and is_default);
insert into public.setting_values (scope, workspace_id, key, value)
values ('workspace', :'ws', 'counter.fiscal_obligation', '"none"'::jsonb) on conflict do nothing;
insert into public.services (workspace_id, name, price_cents, active, inventory_unit, tracking, stockable)
values (:'ws', 'Race honey', 500, true, 'piece', 'lot', true) returning id as item \gset
select id as main from public.stock_locations where workspace_id = :'ws' and code = 'MAIN' \gset
select id as supplier from public.stock_locations where workspace_id = :'ws' and kind = 'supplier' \gset
begin;
select set_config('request.jwt.claims', '{"sub":"$owner","role":"authenticated","aal":"aal2"}', true);
set local role authenticated;
select public.stock_move_v1(:'ws', gen_random_uuid(), jsonb_build_array(
  jsonb_build_object('item_id', :'item', 'quantity', 2, 'from', :'supplier', 'to', :'main',
    'new_lot', jsonb_build_object('code', 'SUP-A', 'expires_on', '2090-01-01', 'total_cost_minor', 100)),
  jsonb_build_object('item_id', :'item', 'quantity', 1, 'from', :'supplier', 'to', :'main',
    'new_lot', jsonb_build_object('code', 'SUP-B', 'expires_on', '2091-01-01', 'total_cost_minor', 100))), 'receipt');
select public.counter_receipt_draft_v1(:'ws', gen_random_uuid(), null, null, jsonb_build_object('source_ref', 'till-1', 'lines',
  jsonb_build_array(jsonb_build_object('item_id', :'item', 'quantity', '3', 'supply', 'goods')))) as d1 \gset
select public.counter_receipt_draft_v1(:'ws', gen_random_uuid(), null, null, jsonb_build_object('source_ref', 'till-2', 'lines',
  jsonb_build_array(jsonb_build_object('item_id', :'item', 'quantity', '3', 'supply', 'goods')))) as d2 \gset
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
on_hand() { q "select coalesce(sum(quantity), 0)::int from public.stock_balances where item_id = '$item' and location_id = '$main'"; }
lots_on_hand() {
  q "select coalesce(string_agg(l.lot_code || '=' || coalesce(s.qty, 0)::int, ' ' order by l.lot_code), '') from public.stock_lots l
       left join (select lot_id, sum(quantity) qty from public.stock_balances where item_id = '$item' and location_id = '$main' group by lot_id) s on s.lot_id = l.id
      where l.item_id = '$item'"
}
# the supplier's side of a receipt is negative by design: only the business's own places count
below_zero() {
  q "select count(*) from public.stock_balances b join public.stock_locations l on l.id = b.location_id
      where b.item_id = '$item' and l.kind <> 'supplier' and b.quantity < 0"
}
# what a receipt's sale took, lot by lot, in the order of the lots
took() {
  q "select coalesce(string_agg(l.lot_code || 'x' || abs(m.quantity)::int, ' ' order by l.lot_code), '') from public.stock_movements m
       join public.stock_lots l on l.id = m.lot_id where m.counter_receipt_id = '$1' and m.reason = 'sale'"
}
moved() { q "select count(*) from public.stock_movements where counter_receipt_id = '$1'"; }
numbered() { q "select (number is not null)::text from public.counter_receipts where id = '$1'"; }
expect "the fixture: 3 jars on hand, in two lots" "$(on_hand)/$(lots_on_hand)" "3/SUP-A=2 SUP-B=1"
# finalize RECEIPT: one till's sale of all 3, paid in cash
finalize() {
  echo "$as_owner select 'sold ' || (public.counter_receipt_finalize_v1('$ws', '$(uid)', '$1', 1,
    jsonb_build_array(jsonb_build_object('kind', 'cash', 'amount_minor', $gross))) ->> 'number');"
}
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

# the first till sells and holds; the second sells the same jars and waits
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
PGAPPNAME="till-last-lot-race" psql "$url" -X -qAt -v ON_ERROR_STOP=1 -v VERBOSITY=verbose >"$scratch/contender" 2>&1 <<SQL &
\set VERBOSITY verbose
begin;
$(finalize "$two")
commit;
SQL
contender=$!
wait_lock "till-last-lot-race"
wait "$holder" || { echo "::error::the first till's sale failed" >&2; cat "$scratch/holder" >&2; exit 1; }
if wait "$contender"; then
  echo "::error::the second till sold jars that the first had already taken" >&2; cat "$scratch/contender" >&2; exit 1
fi
grep -q "^sold " "$scratch/holder" || { echo "::error::the first till did not sell" >&2; cat "$scratch/holder" >&2; exit 1; }
grep -q "DKG03" "$scratch/contender" && grep -q "not_enough" "$scratch/contender" || {
  echo "::error::the second till was not refused DKG03 not_enough" >&2; cat "$scratch/contender" >&2; exit 1
}
expect "the first till took both lots, each once" "$(took "$one")" "SUP-Ax2 SUP-Bx1"
expect "the second till's sale moved nothing and stays a draft" "$(moved "$two")/$(numbered "$two")" "0/false"
expect "nothing is left, and no lot or place is below zero" "$(on_hand)/$(lots_on_hand)/$(below_zero)" "0/SUP-A=0 SUP-B=0/0"
echo "till last lot race: the second till waits for the first, is refused DKG03, and no lot is taken twice"
