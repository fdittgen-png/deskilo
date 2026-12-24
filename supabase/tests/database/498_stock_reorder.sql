-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4294 (0856-0858): reorder points per item and site, low-stock alerts, the replenishment list and the
-- draft order. A point is set by one guarded command; low is read from the ledger per site; one alert
-- per point while it stays low (a repeated movement changes nothing), ended when the stock rises above
-- it; two sites with their own levels alert separately; a second business sees nothing; the list
-- groups by the preferred article in whole purchase units; the draft order carries the article and the
-- unit and is idempotent. Rolled back.
begin;
select plan(66);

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
create or replace function pg_temp.try(p_sql text) returns text language plpgsql as $f$
begin execute p_sql; return 'ok'; exception when others then return sqlstate; end
$f$;
-- a point: user, point id (null: new), revision, request, body
create or replace function pg_temp.point(p_user int, p_point uuid, p_rev int, p_req int, p_body text, p_ws int default 101, p_delegated boolean default false)
returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.save_stock_reorder_point_v1(%L, %L, %L, %L, %L::jsonb)::text',
    pg_temp.u(p_ws), p_point, p_rev, pg_temp.u(p_req), p_body), p_delegated)
$f$;
create or replace function pg_temp.mv(p_req int, p_item int, p_qty text, p_from text, p_to text, p_reason text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.stock_move_v1(%L, %L, %L::jsonb, %L)::text', pg_temp.u(101), pg_temp.u(p_req),
    format('[{"item_id": "%s", "quantity": "%s", "from": "%s", "to": "%s"}]', pg_temp.u(p_item), p_qty, pg_temp.loc(p_from), pg_temp.loc(p_to)), p_reason))
$f$;
create or replace function pg_temp.consume(p_req int, p_item int, p_qty text, p_from text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.stock_consume_v1(%L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req),
    format('[{"item_id": "%s", "quantity": "%s", "from": "%s", "to": "%s"}]', pg_temp.u(p_item), p_qty, pg_temp.loc(p_from), pg_temp.loc('LOSS'))))
$f$;
create or replace function pg_temp.alerts(p_item int default null, p_open boolean default null) returns int language sql volatile as $f$
  select count(*)::int from public.events e where e.workspace_id = pg_temp.u(101) and e.type = 'stock_low'
     and (p_item is null or e.payload ->> 'item_id' = pg_temp.u(p_item)::text)
     and (p_open is null or p_open = not (e.payload ? 'ended'))
$f$;
create or replace function pg_temp.low(p_user int, p_fn text default 'stock_low_v1', p_ws int default 101) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.%s(%L)::text', p_fn, pg_temp.u(p_ws)))
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'reorder-' || n || '@deskilo.test', '', now(), now(), now() from generate_series(1, 4) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Reorder A', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "stockManagement": true, "stockTakeOut": true, "stockReorder": true, "purchases": true, "purchaseOrders": true}', '{"member": ["viewStock"]}'),
  (pg_temp.u(102), 'Reorder B', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(4),
   '{"services": true, "stockManagement": true, "stockReorder": true}', '{}');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id in (pg_temp.u(101), pg_temp.u(102));
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active'),
  (pg_temp.u(204), pg_temp.u(102), pg_temp.u(4), true, true, 'active');
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(301), pg_temp.u(101), 'Beans', 900, true, 'kg', 'none', true),
  (pg_temp.u(302), pg_temp.u(101), 'Mugs', 300, true, 'piece', 'none', true),
  (pg_temp.u(303), pg_temp.u(101), 'Filters', 100, true, 'piece', 'none', true),
  (pg_temp.u(304), pg_temp.u(102), 'Foreign', 100, true, 'piece', 'none', true);
-- #4471: an item's own unit is one of the business's units, so the fixtures say which
insert into public.workspace_units (workspace_id, code, label, dimension, factor_num, factor_den) values
  (pg_temp.u(101), 'carton', 'Carton', 'count', 1, 1);
insert into public.item_units (workspace_id, item_id, unit, factor_num, factor_den) values (pg_temp.u(101), pg_temp.u(302), 'carton', 6, 1);
insert into public.suppliers (id, workspace_id, supplier_number, name) values
  (pg_temp.u(401), pg_temp.u(101), 'S-1', 'Roaster Co'), (pg_temp.u(402), pg_temp.u(101), 'S-2', 'Other Co');
insert into public.stock_locations (workspace_id, kind, code, name, parent_id) values
  (pg_temp.u(101), 'shelf', 'SHELF-A', 'Shelf A', pg_temp.loc('MAIN')),
  (pg_temp.u(101), 'warehouse', 'BRANCH', 'Branch', null);
insert into public.stock_locations (workspace_id, kind, code, name, parent_id) values (pg_temp.u(101), 'shelf', 'BRANCH-S1', 'Branch shelf', pg_temp.loc('BRANCH'));
select pg_temp.mv(900, 301, '10', 'SUPPLIER', 'MAIN', 'receipt');
select pg_temp.mv(901, 302, '10', 'SUPPLIER', 'MAIN', 'receipt');
select pg_temp.mv(902, 302, '10', 'SUPPLIER', 'BRANCH', 'receipt');
select pg_temp.mv(903, 303, '2', 'SUPPLIER', 'MAIN', 'receipt');
-- the preferred articles: beans from S-1 in kg, mugs from S-1 in cartons of 6 (a second, unpreferred one at S-2)
select pg_temp.run_as(pg_temp.u(1), format($q$select public.save_supplier_item_mapping_v1(%L, null, null, %L, %L::jsonb)::text$q$, pg_temp.u(101), pg_temp.u(910),
  format('{"supplier_id": "%s", "item_id": "%s", "article_ref": "BEAN-1", "preferred": true}', pg_temp.u(401), pg_temp.u(301))));
select pg_temp.run_as(pg_temp.u(1), format($q$select public.save_supplier_item_mapping_v1(%L, null, null, %L, %L::jsonb)::text$q$, pg_temp.u(101), pg_temp.u(911),
  format('{"supplier_id": "%s", "item_id": "%s", "article_ref": "MUG-6", "purchase_unit": "carton", "preferred": true}', pg_temp.u(401), pg_temp.u(302))));
select set_config('t.map2', pg_temp.run_as(pg_temp.u(1), format($q$select public.save_supplier_item_mapping_v1(%L, null, null, %L, %L::jsonb)::text$q$, pg_temp.u(101), pg_temp.u(912),
  format('{"supplier_id": "%s", "item_id": "%s", "article_ref": "MUG-O"}', pg_temp.u(402), pg_temp.u(302)))), false);

-- ── setting a point ──
select set_config('t.p1', pg_temp.point(1, null, null, 920, format('{"item_id": "%s", "site_id": "%s", "reorder_point": "5", "reorder_quantity": "20"}', pg_temp.u(301), pg_temp.loc('MAIN'))), false);
select is((current_setting('t.p1')::jsonb ->> 'revision') || ' ' || (current_setting('t.p1')::jsonb ->> 'replayed'), '1 false', 'the owner sets a point for the beans at the main site');
select is((pg_temp.point(1, null, null, 920, format('{"item_id": "%s", "site_id": "%s", "reorder_point": "5", "reorder_quantity": "20"}', pg_temp.u(301), pg_temp.loc('MAIN')))::jsonb ->> 'replayed'), 'true',
  'the same request answers the same point');
select is(pg_temp.point(1, null, null, 920, format('{"item_id": "%s", "site_id": "%s", "reorder_point": "6"}', pg_temp.u(301), pg_temp.loc('MAIN'))) like 'ERR P0001%' or
          pg_temp.point(1, null, null, 920, format('{"item_id": "%s", "site_id": "%s", "reorder_point": "6"}', pg_temp.u(301), pg_temp.loc('MAIN'))) like 'ERR DKG07%', true,
  'another body under that request id is refused');
select is(pg_temp.point(2, null, null, 921, format('{"item_id": "%s", "site_id": "%s", "reorder_point": "5"}', pg_temp.u(302), pg_temp.loc('MAIN'))), 'ERR DKN01 ', 'a member who only sees the stock sets nothing');
select is(pg_temp.point(1, null, null, 922, format('{"item_id": "%s", "site_id": "%s", "reorder_point": "5"}', pg_temp.u(302), pg_temp.loc('MAIN')), 101, true), 'ERR DKN01 ', 'an assistant session sets nothing');
select is(pg_temp.point(1, null, null, 923, format('{"item_id": "%s", "site_id": "%s", "reorder_point": "5"}', pg_temp.u(304), pg_temp.loc('MAIN'))),
  'ERR DKG11 {"field": "item_id", "reason": "item_foreign"}', 'an item of another business is refused');
select is(pg_temp.point(1, null, null, 924, format('{"item_id": "%s", "site_id": "%s", "reorder_point": "5"}', pg_temp.u(302), pg_temp.loc('SHELF-A'))),
  'ERR DKG11 {"field": "site_id", "reason": "site_unknown"}', 'a shelf is not a site');
select is(pg_temp.point(1, null, null, 925, format('{"item_id": "%s", "site_id": "%s", "reorder_point": "5", "reorder_quantity": "6", "target_quantity": "20"}', pg_temp.u(302), pg_temp.loc('MAIN'))),
  'ERR DKG11 {"field": "target_quantity", "reason": "quantity_and_target"}', 'an order quantity and a target together are refused');
select is(pg_temp.point(1, null, null, 926, format('{"item_id": "%s", "site_id": "%s", "reorder_point": "5", "target_quantity": "4"}', pg_temp.u(302), pg_temp.loc('MAIN'))),
  'ERR DKG11 {"field": "target_quantity", "reason": "target_below_point"}', 'a target at or below the point is refused');
select is(pg_temp.point(1, null, null, 927, format('{"item_id": "%s", "site_id": "%s", "reorder_point": "5.1234567"}', pg_temp.u(302), pg_temp.loc('MAIN'))),
  'ERR DKG11 {"field": "reorder_point", "reason": "quantity_invalid"}', 'a quantity has at most six decimals');
select is(pg_temp.point(1, null, null, 928, format('{"item_id": "%s", "site_id": "%s", "reorder_point": "5"}', pg_temp.u(301), pg_temp.loc('MAIN'))),
  'ERR DKG11 {"field": "item_id", "reason": "point_twice"}', 'one point per item and site');
select is(pg_temp.point(1, (current_setting('t.p1')::jsonb ->> 'point_id')::uuid, 7, 929, '{"reorder_point": "6"}'), 'ERR DKG10 ', 'a stale revision is refused');
select is(pg_temp.point(1, (current_setting('t.p1')::jsonb ->> 'point_id')::uuid, 1, 930, format('{"site_id": "%s"}', pg_temp.loc('BRANCH'))),
  'ERR DKG11 {"field": "item_id", "reason": "point_fixed"}', 'what a point is for does not change');
update public.workspaces set feature_flags = feature_flags || '{"stockReorder": false}' where id = pg_temp.u(101);
select is(left(pg_temp.point(1, null, null, 931, format('{"item_id": "%s", "site_id": "%s", "reorder_point": "5"}', pg_temp.u(302), pg_temp.loc('MAIN'))), 9), 'ERR DKG01', 'with the feature off no point is set');
update public.workspaces set feature_flags = feature_flags || '{"stockReorder": true}' where id = pg_temp.u(101);
select is((select count(*) from public.stock_reorder_points where workspace_id = pg_temp.u(101))::int, 1, 'and the refused ones wrote nothing: one point');

-- ── the alert: one while low, ended above, a new one when low again ──
select is(pg_temp.alerts(301), 0, '10 of 5: not low, no alert');
select pg_temp.consume(940, 301, '3', 'MAIN');
select is(pg_temp.alerts(301), 0, '7 of 5: not low');
select pg_temp.consume(941, 301, '2', 'MAIN');
select is(pg_temp.alerts(301) || '/' || pg_temp.alerts(301, true), '1/1', 'at the point (5): exactly one alert, open');
select pg_temp.consume(942, 301, '1', 'MAIN');
select is(pg_temp.alerts(301), 1, 'a further take-out while low raises no second alert');
select pg_temp.mv(943, 301, '4', 'SUPPLIER', 'MAIN', 'receipt');
select is(pg_temp.alerts(301, true) || '/' || pg_temp.alerts(301, false), '0/1', 'a receipt lifting it above the point ends the alert');
select pg_temp.consume(944, 301, '3', 'MAIN');
select is(pg_temp.alerts(301) || '/' || pg_temp.alerts(301, true), '2/1', 'low again: a new alert while the first stays ended');

-- ── two sites with their own levels ──
select pg_temp.point(1, null, null, 950, format('{"item_id": "%s", "site_id": "%s", "reorder_point": "8", "target_quantity": "20"}', pg_temp.u(302), pg_temp.loc('MAIN')));
select pg_temp.point(1, null, null, 951, format('{"item_id": "%s", "site_id": "%s", "reorder_point": "3", "target_quantity": "20"}', pg_temp.u(302), pg_temp.loc('BRANCH')));
select is(pg_temp.alerts(302), 0, 'mugs: 10 at each site, points 8 and 3: none low');
select pg_temp.consume(952, 302, '3', 'MAIN');
select is((select string_agg(e.payload ->> 'site_id', ',') from public.events e where e.type = 'stock_low' and e.payload ->> 'item_id' = pg_temp.u(302)::text),
  pg_temp.loc('MAIN')::text, '3 taken at the main site (7 of 8): only the main site alerts, not the branch (10 of 3)');
select pg_temp.run_as(pg_temp.u(1), format($q$select public.stock_transfer_load_v1(%L, %L, %L, %L::jsonb)::text$q$, pg_temp.u(101), pg_temp.u(953), pg_temp.loc('BRANCH'),
  format('[{"item_id": "%s", "quantity": "1", "from": "%s", "to": "%s"}]', pg_temp.u(302), pg_temp.loc('MAIN'), pg_temp.loc('MAIN'))));
select is(pg_temp.alerts(302), 1, 'goods loaded onto the road leave the site''s count but raise no second alert while it is already low');
-- a point set on a stock already low raises its alert at once
select pg_temp.point(1, null, null, 954, format('{"item_id": "%s", "site_id": "%s", "reorder_point": "5", "reorder_quantity": "10"}', pg_temp.u(303), pg_temp.loc('MAIN')));
select is(pg_temp.alerts(303), 1, 'a point set on a stock already at or below it alerts at once (2 of 5)');

-- ── who sees what ──
select is((select count(*) from public.events where type = 'stock_low' and workspace_id = pg_temp.u(101))::int > 0, true, 'the alerts exist');
select is(pg_temp.run_as(pg_temp.u(2), $q$select count(*)::text from public.events where type = 'stock_low'$q$), '0', 'a member who only sees the stock does not read them');
select is(pg_temp.run_as(pg_temp.u(4), $q$select count(*)::text from public.events where type = 'stock_low'$q$), '0', 'nor does another business');
select is(pg_temp.run_as(pg_temp.u(1), $q$select (count(*) > 0)::text from public.events where type = 'stock_low'$q$), 'true', 'the owner does');
select is(left(pg_temp.low(4), 9), 'ERR DKN01', 'another business reads no list of this one');
select is(jsonb_array_length(pg_temp.low(2)::jsonb -> 'rows') >= 3, true, 'a member who sees the stock reads what is low');
update public.workspaces set role_permissions = '{"member": ["managePurchases"]}' where id = pg_temp.u(101);
select is(jsonb_array_length(pg_temp.low(2)::jsonb -> 'rows') >= 3, true, 'and so does one who manages the purchases');
update public.workspaces set role_permissions = '{"member": ["viewStock"]}' where id = pg_temp.u(101);

-- ── the replenishment list and the draft order ──
select set_config('t.list', pg_temp.low(1, 'stock_replenishment_v1'), false);
select is((select string_agg(l ->> 'article_ref' || ':' || (l ->> 'purchase_unit') || ':' || (l ->> 'quantity'), ',' order by l ->> 'article_ref')
             from jsonb_array_elements(current_setting('t.list')::jsonb -> 'groups') g, jsonb_array_elements(g -> 'lines') l),
  'BEAN-1:kg:20.000000,MUG-6:carton:3', 'the list proposes the reorder quantity (20 kg) and up to the target in whole cartons (13 of 6 = 3)');
select is(jsonb_array_length(current_setting('t.list')::jsonb -> 'no_supplier'), 1, 'Filters (no preferred article) are listed under "no supplier chosen"');
select is(pg_temp.run_as(pg_temp.u(1), format($q$select public.save_supplier_item_mapping_v1(%L, %L, 1, %L, %L::jsonb)::text$q$, pg_temp.u(101), (current_setting('t.map2')::jsonb ->> 'mapping_id')::uuid, pg_temp.u(913), '{"preferred": true}')) like 'ERR DKG11 {"field": "preferred", "reason": "preferred_twice"}',
  true, 'a second preferred article for one item is refused');
select set_config('t.draft', pg_temp.run_as(pg_temp.u(1), format($q$select public.create_replenishment_draft_v1(%L, %L, %L, %L::jsonb)::text$q$, pg_temp.u(101), pg_temp.u(960), pg_temp.u(401),
  format('[{"item_id": "%s", "quantity": "20"}, {"item_id": "%s", "quantity": "3"}]', pg_temp.u(301), pg_temp.u(302)))), false);
select is((select count(*)::int from public.purchase_orders where workspace_id = pg_temp.u(101) and state = 'draft')
          || '/' || (select string_agg(l.description || ':' || l.unit || ':' || l.quantity::text, ',' order by l.description) from public.purchase_order_lines l where l.workspace_id = pg_temp.u(101)),
  '1/BEAN-1 Beans:kg:20,MUG-6 Mugs:carton:3', 'the draft order carries the preferred articles, their units and quantities, and is only a draft');
select is(pg_temp.run_as(pg_temp.u(1), format($q$select public.create_replenishment_draft_v1(%L, %L, %L, %L::jsonb)::text$q$, pg_temp.u(101), pg_temp.u(960), pg_temp.u(401),
  format('[{"item_id": "%s", "quantity": "20"}, {"item_id": "%s", "quantity": "3"}]', pg_temp.u(301), pg_temp.u(302)))), current_setting('t.draft'), 'the same request answers the same draft: no second order');
select is((select count(*)::int from public.purchase_orders where workspace_id = pg_temp.u(101)), 1, 'and makes no second order');
select is(pg_temp.run_as(pg_temp.u(1), format($q$select public.create_replenishment_draft_v1(%L, %L, %L, %L::jsonb)::text$q$, pg_temp.u(101), pg_temp.u(961), pg_temp.u(402),
  format('[{"item_id": "%s", "quantity": "1"}]', pg_temp.u(301)))), 'ERR DKG11 {"field": "lines[0]", "reason": "mapping_unknown"}', 'a line that is not that supplier''s preferred article is refused');
select is(left(pg_temp.run_as(pg_temp.u(2), format($q$select public.create_replenishment_draft_v1(%L, %L, %L, %L::jsonb)::text$q$, pg_temp.u(101), pg_temp.u(962), pg_temp.u(401),
  format('[{"item_id": "%s", "quantity": "1"}]', pg_temp.u(301)))), 7), 'ERR 425', 'a member without managePurchases makes no draft');

-- ── cheap ──
select ok(regexp_replace(pg_get_functiondef('public.stock_movements_reorder()'::regprocedure), '\s+', ' ', 'g') like '%not exists (select 1 from public.stock_reorder_points p where p.item_id = new.item_id and p.active) then return null%',
  'the movement trigger leaves at once for an item without an active point');

-- ── what is on its way and what was promised ──
-- a third business that buys, stocks, sells by order and delivers: user 1 owns it, user 2 approves its bills, member 233
-- is a customer
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(103), 'Reorder C', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"moneyTab": true, "services": true, "stockManagement": true, "stockTakeOut": true, "stockReorder": true,
          "purchases": true, "purchaseOrders": true, "invoicing": true, "standaloneInvoicing": true, "customerQuotes": true,
          "billingCustomers": true, "salesOrders": true, "goodsDelivery": true}',
        '{"admin": ["manageStock"], "member": ["approveExpenses", "viewFinances"]}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id = pg_temp.u(103);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(231), pg_temp.u(103), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(232), pg_temp.u(103), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(233), pg_temp.u(103), pg_temp.u(3), false, false, 'active', '2026-01-01');
update public.profiles set display_name = 'Ana Martin', company = 'Martin SAS', street = '1 rue X',
       postal_code = '75001', city = 'Paris', country_code = 'FR', legal_id = '12345678900012'
 where id = pg_temp.u(3);
insert into public.vat_rates (workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(103), 'Normal 20 %', 20, 'S', true, true, '2000-01-01');
delete from public.validation_policies where workspace_id = pg_temp.u(103);
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(311), pg_temp.u(103), 'Paper', 500, true, 'piece', 'none', true),
  (pg_temp.u(312), pg_temp.u(103), 'Cups', 500, true, 'piece', 'none', true),
  (pg_temp.u(313), pg_temp.u(103), 'Bags', 500, true, 'piece', 'none', true),
  (pg_temp.u(314), pg_temp.u(103), 'Lids', 500, true, 'piece', 'none', true),
  (pg_temp.u(315), pg_temp.u(103), 'Syrup', 900, true, 'piece', 'none', true),
  (pg_temp.u(316), pg_temp.u(103), 'Plates', 500, true, 'piece', 'none', true);
insert into public.workspace_units (workspace_id, code, label, dimension, factor_num, factor_den) values
  (pg_temp.u(103), 'carton', 'Carton', 'count', 1, 1);
insert into public.item_units (workspace_id, item_id, unit, factor_num, factor_den) values (pg_temp.u(103), pg_temp.u(313), 'carton', 12, 1);
insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u(403), pg_temp.u(103), 'S-3', 'Trade Co');
insert into public.stock_locations (workspace_id, kind, code, name, parent_id) values (pg_temp.u(103), 'warehouse', 'BRANCH', 'Branch', null);

-- goods on hand of an item at MAIN
create function pg_temp.stocked(p_req int, p_item int, p_qty text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.stock_move_v1(%L, %L, %L::jsonb, %L)::text', pg_temp.u(103), pg_temp.u(p_req),
    format('[{"item_id": "%s", "quantity": "%s", "from": "%s", "to": "%s"}]', pg_temp.u(p_item), p_qty, pg_temp.loc('SUPPLIER', 103), pg_temp.loc('MAIN', 103)), 'receipt'))
$f$;
-- a purchase order of one item, sent when asked; its JSON
create function pg_temp.buys(p_item int, p_qty text, p_unit text, p_send boolean default true) returns jsonb language plpgsql as $f$
declare v jsonb;
begin
  v := pg_temp.run_as(pg_temp.u(1), format('select public.save_purchase_order_v1(%L, %L, 0, %L::jsonb)::text', pg_temp.u(103), gen_random_uuid(),
    jsonb_build_object('supplier_id', pg_temp.u(403), 'lines', jsonb_build_array(jsonb_build_object(
      'service_id', pg_temp.u(p_item), 'quantity', p_qty, 'unit', p_unit, 'unit_price_cents', 100)))))::jsonb;
  if p_send then
    v := pg_temp.run_as(pg_temp.u(1), format('select public.mark_purchase_order_sent_v1(%L, %L, %s, %L)::text', pg_temp.u(103),
      v ->> 'id', v ->> 'revision', gen_random_uuid()))::jsonb;
  end if;
  return v;
end $f$;
create function pg_temp.arrives(p_order jsonb, p_qty text) returns jsonb language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.record_purchase_order_receipt_v1(%L, %L, %s, %L, %L::jsonb, %L, %L)::text',
    pg_temp.u(103), p_order ->> 'id', p_order ->> 'revision', public.workspace_today(pg_temp.u(103)),
    jsonb_build_array(jsonb_build_object('line_no', 1, 'quantity', p_qty)), '', gen_random_uuid()))::jsonb
$f$;
-- a confirmed customer order of ten of an item; its id
create function pg_temp.promises(p_item int) returns uuid language plpgsql as $f$
declare v_o uuid;
begin
  v_o := (pg_temp.run_as(pg_temp.u(1), format($s$select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, '', 'Goods', %L::jsonb)::text$s$,
    pg_temp.u(103), pg_temp.u(233), jsonb_build_array(jsonb_build_object('description', 'Goods', 'quantity', '10', 'unit_price', '10',
      'basis', 'net', 'supply', 'goods', 'item_id', pg_temp.u(p_item), 'base_quantity', '1',
      'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62')))))::jsonb ->> 'order_id')::uuid;
  perform pg_temp.run_as(pg_temp.u(1), format('select public.confirm_customer_order_v1(%L, %L, 1, 1)::text', pg_temp.u(103), v_o));
  return v_o;
end $f$;
create function pg_temp.owes_goods(p_order uuid) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format($s$select public.customer_order_v1(%L, %L) ->> 'goods_to_deliver'$s$, pg_temp.u(103), p_order))
$f$;
-- the list of what is low, an item's rows as site:on hand:on order:promised:projected:proposed; empty when it is not low
create function pg_temp.figures(p_item int) returns text language sql as $f$
  select coalesce(string_agg(concat_ws(':', r ->> 'site_code', trim_scale((r ->> 'on_hand')::numeric), trim_scale((r ->> 'on_order')::numeric),
           trim_scale((r ->> 'promised')::numeric), trim_scale((r ->> 'projected')::numeric), trim_scale((r ->> 'proposed')::numeric)),
         ',' order by r ->> 'site_code'), '')
    from jsonb_array_elements(pg_temp.low(1, 'stock_low_v1', 103)::jsonb -> 'rows') r where r ->> 'item_id' = pg_temp.u(p_item)::text
$f$;
-- the items a part of the list of what to order names, by name; a supplier's or the ones with none chosen
create function pg_temp.asked(p_part text) returns text language sql as $f$
  select coalesce(string_agg(r ->> 'item_name', ',' order by r ->> 'item_name'), '')
    from jsonb_array_elements(pg_temp.low(1, 'stock_replenishment_v1', 103)::jsonb -> p_part) r
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;
do $points$
begin
  perform pg_temp.stocked(1000, 311, '4'), pg_temp.stocked(1001, 312, '12'), pg_temp.stocked(1002, 313, '4'),
          pg_temp.stocked(1003, 314, '2'), pg_temp.stocked(1004, 316, '12');
  perform pg_temp.point(1, null, null, 1010, format('{"item_id": "%s", "site_id": "%s", "reorder_point": "10", "target_quantity": "20"}', pg_temp.u(311), pg_temp.loc('MAIN', 103)), 103);
  perform pg_temp.point(1, null, null, 1011, format('{"item_id": "%s", "site_id": "%s", "reorder_point": "5", "reorder_quantity": "20"}', pg_temp.u(312), pg_temp.loc('MAIN', 103)), 103);
  perform pg_temp.point(1, null, null, 1012, format('{"item_id": "%s", "site_id": "%s", "reorder_point": "10", "reorder_quantity": "30"}', pg_temp.u(313), pg_temp.loc('MAIN', 103)), 103);
  perform pg_temp.point(1, null, null, 1013, format('{"item_id": "%s", "site_id": "%s", "reorder_point": "5", "target_quantity": "10"}', pg_temp.u(314), pg_temp.loc('MAIN', 103)), 103);
  perform pg_temp.point(1, null, null, 1014, format('{"item_id": "%s", "site_id": "%s", "reorder_point": "5", "target_quantity": "10"}', pg_temp.u(314), pg_temp.loc('BRANCH', 103)), 103);
end $points$;

select is(pg_temp.figures(311), 'MAIN:4:0:0:4:16', '4 on hand, order up to 20: 16 are proposed');
select set_config('t.sent', pg_temp.buys(311, '16', 'piece')::text, false);
select is(pg_temp.figures(311), 'MAIN:4:16:0:20:0', 'the order for 16 is sent: the item is still low and proposed no more');
select is(pg_temp.asked('no_supplier') || '/' || pg_temp.asked('on_its_way'), 'Bags,Lids,Lids/Paper',
  'the list of what to order names it as on its way, not to be ordered');
select pg_temp.run_as(pg_temp.u(1), format('select public.cancel_purchase_order_v1(%L, %L, %s, %L, %L)::text', pg_temp.u(103),
  current_setting('t.sent')::jsonb ->> 'id', current_setting('t.sent')::jsonb ->> 'revision', 'twice', gen_random_uuid()));
select is(pg_temp.figures(311), 'MAIN:4:0:0:4:16', 'the order is cancelled: proposed again');
select set_config('t.half', pg_temp.buys(311, '16', 'piece')::text, false);
select ok(pg_temp.arrives(current_setting('t.half')::jsonb, '8') ->> 'state' = 'partly_received', 'half of a second order arrives');
select is(pg_temp.figures(311), 'MAIN:4:8:0:12:8', 'only the rest of it counts as on order');
select pg_temp.buys(311, '3', 'piece', false);
select is((select trim_scale(o.in_drafts) || ':' || trim_scale(o.on_order) from public.stock_outlook(pg_temp.u(103)) o where o.item_id = pg_temp.u(311)),
  '3:8', 'a draft order is told apart and brings nothing yet');

-- customers' orders
select is(pg_temp.figures(312), '', '12 cups on hand, point 5: not low');
select set_config('t.ten', pg_temp.promises(312)::text, false);
select is(pg_temp.figures(312), 'MAIN:12:0:10:2:20', 'ten promised: listed, 2 projected, and the fixed quantity is proposed');
select is(pg_temp.owes_goods(current_setting('t.ten')::uuid), 'true', 'the order has goods to deliver');
select pg_temp.run_as(pg_temp.u(1), format('select public.deliver_goods_v1(%L, %L, %L, %L::jsonb, %L)::text', pg_temp.u(103), 'order',
  current_setting('t.ten'), (select jsonb_build_array(jsonb_build_object('line_id', l.line_id, 'quantity', '6'))
                               from public.order_goods_left(current_setting('t.ten')::uuid) l), pg_temp.u(1020)));
select is(pg_temp.figures(312), 'MAIN:6:0:4:2:20', 'six of the ten delivered: four are still promised');
update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": false}' where id = pg_temp.u(103);
select set_config('t.plates', pg_temp.promises(316)::text, false);
select is((select trim_scale(o.promised)::text from public.stock_outlook(pg_temp.u(103)) o where o.item_id = pg_temp.u(316)), '10',
  'ten plates promised, deliveries switched off');
do $invoice$
declare v_p jsonb;
begin
  v_p := pg_temp.run_as(pg_temp.u(1), format('select public.prepare_order_invoice_v1(%L, %L, %L, %L)::text', pg_temp.u(103),
    current_setting('t.plates'), public.workspace_today(pg_temp.u(103)), public.workspace_today(pg_temp.u(103)) + 30))::jsonb;
  perform set_config('t.inv', pg_temp.run_as(pg_temp.u(1), format('select public.invoice_customer_order_v1(%L, %L, %s, %L)::text',
    pg_temp.u(103), current_setting('t.plates'), v_p ->> 'draft_revision', pg_temp.u(1021))), false);
end $invoice$;
select is((select trim_scale(sum(b.quantity))::text from public.stock_balances b where b.item_id = pg_temp.u(316) and b.location_id = pg_temp.loc('MAIN', 103)),
  '2', 'their invoice takes them out: ' || current_setting('t.inv'));
select is((select count(*)::int from public.stock_outlook(pg_temp.u(103)) o where o.item_id = pg_temp.u(316) and o.promised > 0), 0,
  'invoiced, their goods are no longer promised');
select is(pg_temp.owes_goods(current_setting('t.plates')::uuid), 'false', 'and the order has none left to deliver');

-- units and places
select pg_temp.buys(313, '2', 'carton');
select is(pg_temp.figures(313), 'MAIN:4:24:0:28:0', 'two cartons of twelve are 24 pieces on order');
insert into public.purchase_orders (id, workspace_id, year, number, supplier_id, currency, created_by_member_id)
values (pg_temp.u(501), pg_temp.u(103), 2026, 900, pg_temp.u(403), 'EUR', pg_temp.u(231));
insert into public.purchase_order_lines (workspace_id, order_id, line_no, service_id, description, quantity, unit, unit_price_cents)
values (pg_temp.u(103), pg_temp.u(501), 1, pg_temp.u(313), 'Bags', 5, 'crate', 0);
select is((select o.unread || ':' || trim_scale(o.in_drafts) from public.stock_outlook(pg_temp.u(103)) o where o.item_id = pg_temp.u(313)), '1:0',
  'a line in a unit without a factor is counted as unread, never guessed');
select pg_temp.buys(314, '3', 'piece');
select is(pg_temp.figures(314), 'BRANCH:0:3:0:0:10,MAIN:2:3:0:2:8', 'two sites with a point each: proposed as before, the order shown at both');
select is((select string_agg(distinct r ->> 'all_places', ',') from jsonb_array_elements(pg_temp.low(1, 'stock_low_v1', 103)::jsonb -> 'rows') r
            where r ->> 'item_id' = pg_temp.u(314)::text), 'true', 'and said to be for all places');

-- the draft takes the terms of the article: the least is always a whole multiple, so 12 stands for a minimum above 7
select pg_temp.run_as(pg_temp.u(1), format($q$select public.save_supplier_item_mapping_v1(%L, null, null, %L, %L::jsonb)::text$q$, pg_temp.u(103), pg_temp.u(1030),
  format('{"supplier_id": "%s", "item_id": "%s", "article_ref": "SYR-6", "preferred": true, "purchase_description": "Syrup by the case", "net_price_cents": 500, "price_currency": "EUR", "min_order_quantity": "12", "order_multiple": "6", "lead_days": 4}', pg_temp.u(403), pg_temp.u(315))));
select pg_temp.run_as(pg_temp.u(1), format($q$select public.save_supplier_item_mapping_v1(%L, null, null, %L, %L::jsonb)::text$q$, pg_temp.u(103), pg_temp.u(1031),
  format('{"supplier_id": "%s", "item_id": "%s", "article_ref": "PAP-1", "preferred": true, "net_price_cents": 300, "price_currency": "USD", "order_multiple": "5", "lead_days": 9}', pg_temp.u(403), pg_temp.u(311))));
create function pg_temp.drafted(p_req int, p_lines text) returns jsonb language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format($q$select public.create_replenishment_draft_v1(%L, %L, %L, %L::jsonb)::text$q$, pg_temp.u(103), pg_temp.u(p_req), pg_temp.u(403), p_lines))::jsonb
$f$;
create function pg_temp.lines_of(p_order jsonb) returns text language sql stable as $f$
  select string_agg(concat_ws(':', l.description, trim_scale(l.quantity), l.unit_price_cents), ',' order by l.line_no)
    from public.purchase_order_lines l where l.order_id = (p_order ->> 'id')::uuid
$f$;
select set_config('t.syrup', pg_temp.drafted(1040, format('[{"item_id": "%s", "quantity": "7"}]', pg_temp.u(315)))::text, false);
select is(pg_temp.lines_of(current_setting('t.syrup')::jsonb) || '/' || (current_setting('t.syrup')::jsonb ->> 'without_price'),
  'Syrup by the case:12:500/0', '7 needed, at least 12, by sixes: 12 at 5.00, under the supplier''s name for it');
select set_config('t.two', pg_temp.drafted(1041, format('[{"item_id": "%s", "quantity": "13"}, {"item_id": "%s", "quantity": "8"}]', pg_temp.u(315), pg_temp.u(311)))::text, false);
select is(pg_temp.lines_of(current_setting('t.two')::jsonb) || '/' || (current_setting('t.two')::jsonb ->> 'without_price'),
  'Syrup by the case:18:500,PAP-1 Paper:10:0/1', '13 go up to 18 and 8 up to 10; a price in dollars stays 0 and is counted');
select is((select o.expected_on - public.workspace_today(o.workspace_id) from public.purchase_orders o where o.id = (current_setting('t.two')::jsonb ->> 'id')::uuid), 9,
  'the longest lead time gives the expected day');

-- that draft sent, received and billed as ordered is not held
create function pg_temp.rev(p_purchase text) returns int language sql security definer as $f$
  select revision from public.purchase_documents where id = p_purchase::uuid
$f$;
do $bill$
declare v_order jsonb := current_setting('t.syrup')::jsonb; v_id text;
begin
  v_order := pg_temp.run_as(pg_temp.u(1), format('select public.mark_purchase_order_sent_v1(%L, %L, %s, %L)::text', pg_temp.u(103),
    v_order ->> 'id', v_order ->> 'revision', gen_random_uuid()))::jsonb;
  perform pg_temp.arrives(v_order, '12');
  v_id := pg_temp.run_as(pg_temp.u(1), format('select public.save_purchase_draft_v1(%L, %L, 0, %L::jsonb)::text', pg_temp.u(103), gen_random_uuid(),
    jsonb_build_object('kind', 'bill', 'original_date', public.workspace_today(pg_temp.u(103)), 'supplier_id', pg_temp.u(403), 'original_reference', 'SYR-1', 'due_on', public.workspace_today(pg_temp.u(103)) + 30, 'payer_kind', 'unpaid',
      'lines', jsonb_build_array(jsonb_build_object('description', 'Syrup', 'net_cents', 6000, 'tax_cents', 1200, 'gross_cents', 7200, 'tax_rate_percent', 20)))))::jsonb ->> 'purchase_id';
  perform pg_temp.run_as(pg_temp.u(1), format('select public.link_purchase_to_order_v1(%L, %L, %L)::text', pg_temp.u(103), v_id, v_order ->> 'id'));
  perform pg_temp.run_as(pg_temp.u(1), format('select public.submit_purchase_v1(%L, %L, %s, %L)::text', pg_temp.u(103), v_id, pg_temp.rev(v_id), gen_random_uuid()));
  perform pg_temp.run_as(pg_temp.u(2), format('select public.decide_purchase_v1(%L, %L, %s, true, %L, %L)::text', pg_temp.u(103), v_id, pg_temp.rev(v_id), '', gen_random_uuid()));
  perform set_config('t.bill', v_id, false);
end $bill$;
select is((select o.state || ':' || coalesce(nullif(o.hold_reason, ''), 'none') from public.purchase_obligations o where o.purchase_id = current_setting('t.bill')::uuid),
  'open:none', 'billed at 60.00 net, the bill is not held');

-- eight ordered, six received: the two that never come are closed and count no more
select set_config('t.rest', pg_temp.arrives(pg_temp.buys(315, '8', 'piece'), '6')::text, false);
select is((select trim_scale(o.on_order)::text from public.stock_outlook(pg_temp.u(103)) o where o.item_id = pg_temp.u(315)), '2',
  'six of eight arrived: two are on order');
do $rest$ begin
  perform pg_temp.run_as(pg_temp.u(1), format('select public.close_purchase_order_rest_v1(%L, %L, %s, %L, %L)::text', pg_temp.u(103),
    current_setting('t.rest')::jsonb ->> 'id', current_setting('t.rest')::jsonb ->> 'revision', 'no longer made', gen_random_uuid()));
end $rest$;
select is((select trim_scale(o.on_order)::text from public.stock_outlook(pg_temp.u(103)) o where o.item_id = pg_temp.u(315)), '0',
  'the rest is closed: nothing of it is on order');

select * from finish();
rollback;
