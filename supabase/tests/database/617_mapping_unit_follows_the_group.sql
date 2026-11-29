-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4479 (1012): a supplier article without a unit of its own is bought in the unit its item's group buys the item in -- in the "What to
-- order" list (converted by the group's factor, rounded up to whole units) and on the draft order made from it. An article with a unit of
-- its own, an item whose group names none, and a group unit without a factor read as before. Rolled back.
begin;
select plan(11);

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
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || d, '');
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
create or replace function pg_temp.loc(p_code text, p_ws int default 101) returns uuid language sql stable as $f$
  select id from public.stock_locations where workspace_id = pg_temp.u(p_ws) and code = p_code
$f$;
create or replace function pg_temp.point(p_user int, p_req int, p_body text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.save_stock_reorder_point_v1(%L, null, null, %L, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(p_req), p_body))
$f$;
create or replace function pg_temp.mv(p_req int, p_item int, p_qty text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.stock_move_v1(%L, %L, %L::jsonb, ''receipt'')::text', pg_temp.u(101), pg_temp.u(p_req),
    format('[{"item_id": "%s", "quantity": "%s", "from": "%s", "to": "%s"}]', pg_temp.u(p_item), p_qty, pg_temp.loc('SUPPLIER'), pg_temp.loc('MAIN'))))
$f$;
create or replace function pg_temp.map(p_req int, p_supplier int, p_item int, p_ref text, p_unit text default null) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.save_supplier_item_mapping_v1(%L, null, null, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req),
    format('{"supplier_id": "%s", "item_id": "%s", "article_ref": "%s", "preferred": true%s}', pg_temp.u(p_supplier), pg_temp.u(p_item), p_ref,
      case when p_unit is null then '' else format(', "purchase_unit": "%s"', p_unit) end)))
$f$;
create or replace function pg_temp.list() returns jsonb language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.stock_replenishment_v1(%L)::text', pg_temp.u(101)))::jsonb
$f$;
create or replace function pg_temp.line(p_ref text) returns text language sql as $f$
  select l ->> 'purchase_unit' || ':' || (l ->> 'quantity') from jsonb_array_elements(pg_temp.list() -> 'groups') g, jsonb_array_elements(g -> 'lines') l where l ->> 'article_ref' = p_ref
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'group-unit-' || n || '@deskilo.test', '', now(), now(), now() from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Group units', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "stockManagement": true, "stockTakeOut": true, "stockReorder": true, "purchases": true, "purchaseOrders": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active');
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(301), pg_temp.u(101), 'Beans', 900, true, 'kg', 'none', true),
  (pg_temp.u(302), pg_temp.u(101), 'Mugs', 300, true, 'piece', 'none', true),
  (pg_temp.u(303), pg_temp.u(101), 'Cups', 200, true, 'piece', 'none', true),
  (pg_temp.u(304), pg_temp.u(101), 'Plates', 400, true, 'piece', 'none', true),
  (pg_temp.u(305), pg_temp.u(101), 'Spoons', 100, true, 'piece', 'none', true);
insert into public.workspace_units (workspace_id, code, label, dimension, factor_num, factor_den) values
  (pg_temp.u(101), 'carton', 'Carton', 'count', 1, 1),
  (pg_temp.u(101), 'crate', 'Crate', 'count', 1, 1);
insert into public.item_units (workspace_id, item_id, unit, factor_num, factor_den) values (pg_temp.u(101), pg_temp.u(302), 'carton', 6, 1);
-- the units the items are in force with: Cups buy in crates of 24 (the item's own value, as its group's would be), Plates name a crate but no
-- factor, Spoons buy in their own unit
update public.services set default_purchase_unit = 'crate', default_purchase_factor_num = 24, default_purchase_factor_den = 1 where id = pg_temp.u(303);
update public.services set default_purchase_unit = 'crate' where id = pg_temp.u(304);
update public.services set default_purchase_unit = 'piece', default_purchase_factor_num = 1, default_purchase_factor_den = 1 where id = pg_temp.u(305);
insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u(401), pg_temp.u(101), 'S-1', 'Roaster Co');

select pg_temp.mv(900, 301, '3');
select pg_temp.mv(901, 302, '3');
select pg_temp.mv(902, 303, '3');
select pg_temp.mv(903, 304, '3');
select pg_temp.mv(904, 305, '3');
select pg_temp.point(1, 910, format('{"item_id": "%s", "site_id": "%s", "reorder_point": "5", "reorder_quantity": "20"}', pg_temp.u(301), pg_temp.loc('MAIN')));
select pg_temp.point(1, 911, format('{"item_id": "%s", "site_id": "%s", "reorder_point": "5", "reorder_quantity": "50"}', pg_temp.u(302), pg_temp.loc('MAIN')));
select pg_temp.point(1, 912, format('{"item_id": "%s", "site_id": "%s", "reorder_point": "5", "reorder_quantity": "50"}', pg_temp.u(303), pg_temp.loc('MAIN')));
select pg_temp.point(1, 913, format('{"item_id": "%s", "site_id": "%s", "reorder_point": "5", "reorder_quantity": "50"}', pg_temp.u(304), pg_temp.loc('MAIN')));
select pg_temp.point(1, 914, format('{"item_id": "%s", "site_id": "%s", "reorder_point": "5", "reorder_quantity": "50"}', pg_temp.u(305), pg_temp.loc('MAIN')));
select pg_temp.map(920, 401, 301, 'BEAN-1');
select pg_temp.map(921, 401, 302, 'MUG-6', 'carton');
select pg_temp.map(922, 401, 303, 'CUP-C');
select pg_temp.map(923, 401, 304, 'PLATE-C');
select pg_temp.map(924, 401, 305, 'SPOON-C');

-- The unit an article is bought in.
select is(public.supplier_mapping_unit(pg_temp.u(101), pg_temp.u(303), null), 'crate', 'an article without a unit reads the unit its item is bought in');
select is(public.supplier_mapping_unit(pg_temp.u(101), pg_temp.u(303), 'carton'), 'carton', 'an article with a unit of its own keeps it');
select is(public.supplier_mapping_unit(pg_temp.u(101), pg_temp.u(304), null), null, 'a unit without a factor to the inventory unit is not read');
select is(public.supplier_mapping_unit(pg_temp.u(101), pg_temp.u(301), null), null, 'an item whose group names no unit reads the item''s own');
select is(public.supplier_mapping_unit(pg_temp.u(999), pg_temp.u(303), null), null, 'and an item of another business reads nothing');

-- The list.
select is(pg_temp.line('CUP-C'), 'crate:3', '50 cups in crates of 24: three crates');
select is(pg_temp.line('MUG-6'), 'carton:9', 'an article''s own unit converts as before: 50 mugs in cartons of 6 = 9');
select is(pg_temp.line('BEAN-1'), 'kg:20.000000', 'an item with no group unit stays in its own unit');
select is(pg_temp.line('PLATE-C'), 'piece:50.000000', 'a group unit without a factor: the inventory unit and quantity');
select is(pg_temp.line('SPOON-C'), 'piece:50', 'a group unit equal to the item''s own unit changes nothing');

-- The draft order made from it.
select pg_temp.run_as(pg_temp.u(1), format($q$select public.create_replenishment_draft_v1(%L, %L, %L, %L::jsonb)::text$q$, pg_temp.u(101), pg_temp.u(960), pg_temp.u(401),
  format('[{"item_id": "%s", "quantity": "3"}, {"item_id": "%s", "quantity": "20"}]', pg_temp.u(303), pg_temp.u(301))));
select is((select string_agg(l.description || ':' || l.unit || ':' || l.quantity::text, ',' order by l.description) from public.purchase_order_lines l where l.workspace_id = pg_temp.u(101)),
  'BEAN-1 Beans:kg:20,CUP-C Cups:crate:3', 'the draft order carries the crate for the cups and the kilo for the beans');

select * from finish();
rollback;
