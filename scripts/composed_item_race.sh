#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Two races of an item made of others. First: two tills sell the last portion of one drink, made of one cup, at the same
# moment. The holder finalizes and keeps its transaction open; the contender WAITS (a sale locks the sold items and all
# their components before it plans), then is refused DKG03: one receipt sold, the cup is at zero, the other moved nothing.
# Second: a sale beside a save of the composition. The holder saves a new revision and keeps its transaction open; the
# sale waits for it and takes the parts of one revision only, the new one. A holder that never took its lock or a
# contender that never waited fails the script. Fresh ids per run; the cleanup removes the business.
set -euo pipefail
url=${1:?usage: composed_item_race.sh DATABASE_URL}
uid() { uuidgen | tr 'A-Z' 'a-z'; }
owner=$(uid)
scratch=$(mktemp -d)
cleanup() {
  local original_status=$?
  if [[ -n "${ws:-}" ]]; then
    psql "$url" -X -q -v ON_ERROR_STOP=1 >/dev/null 2>&1 <<SQL ||
delete from public.workspaces where id = '$ws';
SQL
      echo "::warning::composed item race fixture cleanup failed" >&2
  fi
  rm -rf "$scratch"
  exit "$original_status"
}
trap cleanup EXIT
. "$(dirname "${BASH_SOURCE[0]}")/lib/race.sh"
as_owner="select set_config('request.jwt.claims', '{\"sub\":\"$owner\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', true); set local role authenticated;"
fixture=$(psql "$url" -X -qAt -v ON_ERROR_STOP=1 <<SQL | tail -1
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('$owner', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$owner@composed-race.test', '', now(), now(), now());
begin;
$as_owner
select public.create_workspace('Composed item race', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null) as ws \gset
reset role;
commit;
update public.workspaces
   set feature_flags = coalesce(feature_flags, '{}'::jsonb)
         || '{"invoicing": true, "standaloneInvoicing": true, "services": true, "counterReceipts": true, "stockManagement": true, "stockTakeOut": true, "stockRecipes": true}',
       vat_regime = 'vat_registered'
 where id = :'ws';
insert into public.vat_rates (workspace_id, label, percent, category, is_default, group_key)
select :'ws', 'Standard', 20, 'S', true, 'standard'
 where not exists (select 1 from public.vat_rates where workspace_id = :'ws' and is_default);
insert into public.setting_values (scope, workspace_id, key, value)
values ('workspace', :'ws', 'counter.fiscal_obligation', '"none"'::jsonb) on conflict do nothing;
insert into public.services (workspace_id, name, price_cents, active, inventory_unit, tracking, stockable)
values (:'ws', 'Race drink', 500, true, 'piece', 'none', true) returning id as drink \gset
insert into public.services (workspace_id, name, price_cents, active, inventory_unit, tracking, stockable)
values (:'ws', 'Race cup', 100, true, 'piece', 'none', true) returning id as cup \gset
insert into public.services (workspace_id, name, price_cents, active, inventory_unit, tracking, stockable)
values (:'ws', 'Race lid', 100, true, 'piece', 'none', true) returning id as lid \gset
select id as main from public.stock_locations where workspace_id = :'ws' and code = 'MAIN' \gset
select id as supplier from public.stock_locations where workspace_id = :'ws' and kind = 'supplier' \gset
begin;
$as_owner
select public.stock_move_v1(:'ws', gen_random_uuid(), jsonb_build_array(
  jsonb_build_object('item_id', :'cup', 'quantity', 1, 'from', :'supplier', 'to', :'main'),
  jsonb_build_object('item_id', :'lid', 'quantity', 5, 'from', :'supplier', 'to', :'main')), 'receipt');
select public.save_item_composition_v1(:'ws', :'drink', null, 0, gen_random_uuid(),
  jsonb_build_array(jsonb_build_object('item_id', :'cup', 'quantity', '1', 'unit', 'piece', 'waste_percent', '0')));
select public.counter_receipt_draft_v1(:'ws', gen_random_uuid(), null, null, jsonb_build_object('source_ref', 'till-1', 'lines',
  jsonb_build_array(jsonb_build_object('item_id', :'drink', 'quantity', '1', 'supply', 'goods')))) as d1 \gset
select public.counter_receipt_draft_v1(:'ws', gen_random_uuid(), null, null, jsonb_build_object('source_ref', 'till-2', 'lines',
  jsonb_build_array(jsonb_build_object('item_id', :'drink', 'quantity', '1', 'supply', 'goods')))) as d2 \gset
reset role;
commit;
select :'d1'::jsonb ->> 'receipt_id' as one \gset
select :'d2'::jsonb ->> 'receipt_id' as two \gset
select (:'d1'::jsonb #>> '{totals,gross_minor}') as gross \gset
\echo :ws :drink :cup :lid :main :one :two :gross
SQL
)
read -r ws drink cup lid main one two gross <<<"$fixture"
for v in "$ws" "$drink" "$cup" "$lid" "$main" "$one" "$two"; do
  [[ "$v" =~ ^[0-9a-f-]{36}$ ]] || { echo "::error::fixture incomplete: '$fixture'" >&2; exit 1; }
done
[[ "$gross" =~ ^[0-9]+$ ]] || { echo "::error::fixture has no total: '$fixture'" >&2; exit 1; }
# what MAIN holds of an item
on_hand() { q "select coalesce(sum(quantity), 0)::int from public.stock_balances where item_id = '$1' and location_id = '$main'"; }
# the names a receipt's sale took, with the number of compositions and the highest revision they came from
took() {
  q "select coalesce(string_agg(s.name, ',' order by s.name), '') || '/' || count(distinct m.composition_id) || '/' || coalesce(max(c.revision), 0)
       from public.stock_movements m join public.services s on s.id = m.item_id left join public.item_compositions c on c.id = m.composition_id
      where m.counter_receipt_id = '$1' and m.reason = 'sale'"
}
# finalize RECEIPT: one till's sale of one drink, paid in cash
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

# hold NAME SQL: runs it and keeps its transaction open until the contender has waited
hold() {
  psql "$url" -X -qAt -v ON_ERROR_STOP=1 >"$scratch/$1.holder" 2>&1 <<SQL &
begin;
$2
reset role;
\! touch '$scratch/$1.ready'
select pg_sleep(5);
commit;
SQL
  holder=$!
  wait_marker "$scratch/$1.ready"
}
# contend NAME RECEIPT: the other till, in a process of its own
contend() {
  PGAPPNAME="composed-$1" psql "$url" -X -qAt -v ON_ERROR_STOP=1 -v VERBOSITY=verbose >"$scratch/$1.contender" 2>&1 <<SQL &
begin;
$(finalize "$2")
reset role;
commit;
SQL
  contender=$!
  wait_lock "composed-$1"
}

expect "the fixture: one cup and five lids" "$(on_hand "$cup")/$(on_hand "$lid")" "1/5"
hold portion "$(finalize "$one")"
contend portion "$two"
wait "$holder"
refused=0; wait "$contender" || refused=1
expect "the second till is refused" "$refused/$(grep -c 'DKG03' "$scratch/portion.contender" || true)" "1/1"
expect "the first took the cup, the second nothing" "$(took "$one") $(took "$two")" "Race cup/1/1 /0/0"
expect "the stock ends at zero" "$(on_hand "$cup")" "0"

hold save "$as_owner select public.save_item_composition_v1('$ws', '$drink', null, 1, '$(uid)', jsonb_build_array(
  jsonb_build_object('item_id', '$lid', 'quantity', '2', 'unit', 'piece', 'waste_percent', '0')));"
contend save "$two"
wait "$holder"
wait "$contender" || { cat "$scratch/save.contender" >&2; echo "::error::the sale beside the save failed" >&2; exit 1; }
expect "the sale takes the parts of one revision, the saved one" "$(took "$two")" "Race lid/1/2"
expect "and leaves three lids" "$(on_hand "$lid")" "3"
echo "composed item race: ok"
