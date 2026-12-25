-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The opening stock with its cost (1379): goods on the shelves on the first day are booked with what they cost, or with
-- the word that nobody knows it, and the stock value says so. A new lot with neither, "known" beside no cost, "unknown"
-- beside a cost and the words of a put-away on any other reason are refused; the same request twice books once; whoever
-- may not approve adjustments makes no opening; a second opening of an item is booked like the first. Rolled back.
begin;
select plan(32);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.run_as(p_user uuid, p_sql text, p_delegated boolean default false)
returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims',
    case when p_user is null then '' else
    (jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')
     || case when p_delegated then '{"client_id": "assistant"}'::jsonb else '{}'::jsonb end)::text end, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    v := 'ERR ' || sqlstate;
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
create or replace function pg_temp.place(p_kind text, p_ws int default 101) returns uuid language sql stable as $f$
  select id from public.stock_locations where workspace_id = pg_temp.u(p_ws) and kind = p_kind order by created_datetime limit 1
$f$;
create or replace function pg_temp.loc(p_code text, p_ws int default 101) returns uuid language sql stable as $f$
  select id from public.stock_locations where workspace_id = pg_temp.u(p_ws) and code = p_code
$f$;
-- one line of a move: item, quantity, places, what the new lot says (null: no new lot), the pieces' tags
create or replace function pg_temp.line(p_item int, p_qty text, p_from uuid, p_to uuid, p_lot jsonb, p_units jsonb default null) returns jsonb language sql as $f$
  select jsonb_strip_nulls(jsonb_build_object('item_id', pg_temp.u(p_item), 'quantity', p_qty, 'from', p_from, 'to', p_to, 'units', p_units))
         || case when p_lot is null then '{}'::jsonb else jsonb_build_object('new_lot', p_lot) end
$f$;
create or replace function pg_temp.mv(p_user int, p_req int, p_reason text, p_lines jsonb) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.stock_move_v1(%L, %L, %L::jsonb, %L)::text', pg_temp.u(101), pg_temp.u(p_req), p_lines, p_reason))
$f$;
-- the opening of one item in MAIN
create or replace function pg_temp.opens(p_user int, p_req int, p_item int, p_qty text, p_lot jsonb, p_units jsonb default null) returns text language sql as $f$
  select pg_temp.mv(p_user, p_req, 'opening', jsonb_build_array(pg_temp.line(p_item, p_qty, pg_temp.place('opening'), pg_temp.loc('MAIN'), p_lot, p_units)))
$f$;
create or replace function pg_temp.onhand(p_item int) returns numeric language sql stable as $f$
  select coalesce(sum(quantity), 0) from public.stock_balances where item_id = pg_temp.u(p_item) and location_id = pg_temp.loc('MAIN')
$f$;
-- the stock value as the owner reads it: the total, whether it is complete, and why goods are not counted
create or replace function pg_temp.worth() returns text language sql as $f$
  select concat_ws(' ', v ->> 'known_total_minor', v ->> 'complete', v #>> '{uncosted,0,reason}')
    from (select pg_temp.run_as(pg_temp.u(1), format('select public.stock_valuation_v1(%L)::text', pg_temp.u(101)))::jsonb v) x
$f$;
-- what a person reads as never moved: the last digits of the item, and of the variant
create or replace function pg_temp.unmoved(p_user int) returns text language sql as $f$
  select case when v like 'ERR%' then v else (select string_agg(right(x ->> 'item_id', 3) || coalesce('/' || right(x ->> 'variant_id', 3), ''), ' ' order by n)
                                                from jsonb_array_elements(v::jsonb) with ordinality t(x, n)) end
    from (select pg_temp.run_as(pg_temp.u(p_user), format('select public.stock_never_moved_v1(%L)::text', pg_temp.u(101))) v) y
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'opn-' || n || '@deskilo.test', '', now(), now(), now() from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Opening A', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "stockManagement": true, "stockLots": true, "stockTags": true}', '{"member": ["viewStock"], "admin": ["manageStock"]}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, true, 'active');
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable, tag_mode) values
  (pg_temp.u(301), pg_temp.u(101), 'Chairs', 24000, true, 'piece', 'none', true, null),
  (pg_temp.u(302), pg_temp.u(101), 'Desks', 40000, true, 'piece', 'none', true, null),
  (pg_temp.u(303), pg_temp.u(101), 'Beans', 900, true, 'kg', 'lot', true, null),
  (pg_temp.u(304), pg_temp.u(101), 'Drills', 900, true, 'piece', 'serial', true, 'per_unit'),
  (pg_temp.u(305), pg_temp.u(101), 'Shirts', 900, true, 'piece', 'none', true, null);
insert into public.item_variants (id, workspace_id, item_id, canonical) values
  (pg_temp.u(311), pg_temp.u(101), pg_temp.u(305), 'colour:blue'), (pg_temp.u(312), pg_temp.u(101), pg_temp.u(305), 'colour:red');

-- ── with a cost ──
select is(pg_temp.unmoved(1), '303 301 302 304 305/311 305/312', 'nothing moved yet: every item, and each variant of an item kept by variant');
select is(pg_temp.worth(), '0 true', 'an empty shelf is worth nothing, and that is complete');
select is(pg_temp.opens(1, 900, 301, '14', '{"total_cost_minor": 168000}') like '{%', true, '14 chairs that cost 120.00 each are entered as the opening stock');
select is(pg_temp.onhand(301), 14::numeric, 'they are on the shelf');
select is(pg_temp.worth(), '168000 true', 'and the stock is worth 1,680.00');
select is((select reason || ' ' || quantity::text from public.stock_movements where item_id = pg_temp.u(301)), 'opening 14.000000', 'as one movement with the reason opening');
select is(pg_temp.opens(1, 900, 301, '14', '{"total_cost_minor": 168000}') like '{%', true, 'the same request again answers what was booked');
select is(pg_temp.onhand(301), 14::numeric, 'and books nothing a second time');

-- ── nobody knows the cost ──
select is(pg_temp.opens(1, 901, 302, '3', '{"cost_state": "unknown"}') like '{%', true, 'three desks whose cost nobody knows are entered');
select is(pg_temp.onhand(302), 3::numeric, 'they are on the shelf');
select is(pg_temp.worth(), '168000 false cost_unknown', 'the value counts the chairs only, and says that a cost is unknown');
select is((select cost_state || ' ' || total_cost_minor::text || ' ' || quantity_received::text from public.stock_lots where item_id = pg_temp.u(302)), 'unknown 0 3.000000',
  'the goods are kept as goods of unknown cost');

-- ── refused, and nothing moves ──
select is(pg_temp.opens(1, 902, 302, '1', '{}'), 'ERR DKG06', 'an opening that says neither a cost nor that it is unknown is refused');
select is(pg_temp.opens(1, 903, 302, '1', '{"cost_state": "known"}'), 'ERR DKG11', '"known" beside no cost is refused');
select is(pg_temp.opens(1, 904, 302, '1', '{"cost_state": "unknown", "total_cost_minor": 100}'), 'ERR DKG11', '"unknown" beside a cost is refused');
select is(pg_temp.opens(1, 905, 302, '1', '{"cost_state": "unknown", "quantity_received": "9"}'), 'ERR DKG11', 'the quantity received is the put-away''s own word');
select is(pg_temp.opens(1, 906, 302, '1', '{"total_cost_minor": 100, "cost_source": "order_price"}'), 'ERR DKG11', 'and so is where a cost comes from');
select is(pg_temp.mv(1, 907, 'adjustment', jsonb_build_array(pg_temp.line(302, '1', pg_temp.place('loss'), pg_temp.loc('MAIN'), '{"cost_state": "unknown"}'))), 'ERR DKG11',
  'an adjustment never says that a cost is unknown');
select is(pg_temp.mv(1, 908, 'receipt', jsonb_build_array(pg_temp.line(302, '1', pg_temp.place('supplier'), pg_temp.loc('MAIN'), '{"cost_state": "unknown"}'))), 'ERR DKG11',
  'nor does a receipt by hand');
select is(pg_temp.opens(3, 909, 302, '1', '{"cost_state": "unknown"}'), 'ERR DKN01', 'whoever may not approve adjustments makes no opening');
select is(pg_temp.onhand(302), 3::numeric, 'nothing of the refused lines moved');

-- ── what can still be entered ──
select is(pg_temp.unmoved(1), '303 304 305/311 305/312', 'the chairs and the desks moved, and are not offered again');
select is(pg_temp.mv(1, 920, 'opening', jsonb_build_array(pg_temp.line(305, '4', pg_temp.place('opening'), pg_temp.loc('MAIN'), '{"cost_state": "unknown"}') || jsonb_build_object('variant_id', pg_temp.u(311)))) like '{%', true, 'a variant is entered by itself');
select is(pg_temp.unmoved(1), '303 304 305/312', 'and the other variant is still offered');
select is(pg_temp.unmoved(2), 'ERR DKN01', 'whoever does not belong to the business reads nothing');

-- ── a second opening, a lot with its code, a piece with its number ──
select is(pg_temp.opens(1, 910, 301, '2', '{"total_cost_minor": 20000}') like '{%', true, 'a second opening of the same item is taken');
select is(pg_temp.onhand(301), 16::numeric, 'and booked beside the first');
select is(pg_temp.opens(1, 911, 303, '1.5', '{"code": "L-1", "total_cost_minor": 1500}') like '{%', true, 'goods tracked by lot are entered with the code of the lot');
select is((select lot_code || ' ' || quantity_received::text from public.stock_lots where item_id = pg_temp.u(303)), 'L-1 1.500000', 'which the lot keeps');
select is(pg_temp.opens(1, 912, 304, '2', '{"cost_state": "unknown"}', '[{"tag": "04A1B2C3D401"}, {"tag": "04A1B2C3D402"}]') like '{%', true, 'goods with a number each are entered with their numbers');
select is((select count(*)::int from public.stock_tagged_units where item_id = pg_temp.u(304) and location_id = pg_temp.loc('MAIN')), 2, 'and each piece is on the shelf under its own');
select is(pg_temp.worth(), '189500 false cost_unknown', 'and the value counts every cost that is known');

select * from finish();
rollback;
