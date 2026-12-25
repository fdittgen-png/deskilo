-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A delivery names what leaves (1397): an item kept piece by piece names every piece, a lot may be chosen, and a pick that
-- cannot leave is refused with its line and number. The day and the place can be said. An order freezes how its lines are
-- tracked and tells which lots and pieces left, read from the movements. Rolled back.
begin;
select plan(65);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00008592' || lpad(n::text, 4, '0'))::uuid;
$$;
-- the day of the business: workspace_today is not the caller's to execute, so the fixture reads it as its owner
create function pg_temp.today() returns date language sql stable security definer as $$
  select public.workspace_today(pg_temp.u(101))
$$;
-- the answer of [p_sql] as user n, or ERR, the code and its detail
create function pg_temp.run_as(n int, p_sql text, p_claims jsonb default '{}'::jsonb) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims',
    (json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::jsonb || p_claims)::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  return coalesce(v, 'null');
end $f$;
create function pg_temp.code(p_answer text) returns text language sql immutable as $$
  select case when p_answer like 'ERR %' then split_part(p_answer, ' ', 2) else 'ok' end
$$;
create function pg_temp.loc(p_code text) returns uuid language sql stable as $f$
  select id from public.stock_locations where workspace_id = pg_temp.u(101) and code = p_code
$f$;
create function pg_temp.place(p_kind text) returns uuid language sql stable as $f$
  select id from public.stock_locations where workspace_id = pg_temp.u(101) and kind = p_kind order by created_datetime limit 1
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'deliverypicks' || n || '@example.test', '', now(), now(), now() from generate_series(1, 4) n;
-- 1 the owner of business 101; 2 a coworker there without any right; 3 an administrator there; 4 the owner of business 102
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
select pg_temp.u(100 + n), 'Delivery picks ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(case n when 1 then 1 else 4 end),
       '{"invoicing": true, "standaloneInvoicing": true, "customerQuotes": true, "services": true, "stockManagement": true,
         "goodsDelivery": true, "stockTags": true, "billingCustomers": true, "salesOrders": true, "configurableSettings": true}',
       '{"admin": ["manageStock", "issueInvoices"]}',
       'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
       '4 avenue de Castelnau, 34120 Pézenas' from generate_series(1, 2) n;
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where vat_regime_confirmed_at is null;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, true, 'active', '2026-01-01'),
       (pg_temp.u(204), pg_temp.u(102), pg_temp.u(4), true, true, 'active', '2026-01-01');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01');
insert into public.item_groups (id, workspace_id, name, tracking) values (pg_temp.u(501), pg_temp.u(101), 'Tea group', 'lot');
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable, tag_mode, group_id) values
  (pg_temp.u(401), pg_temp.u(101), 'Mugs', 1000, true, 'piece', 'none', true, null, null),
  (pg_temp.u(402), pg_temp.u(101), 'Baskets', 1000, true, 'piece', 'serial', true, 'per_unit', null),
  (pg_temp.u(403), pg_temp.u(101), 'Teas', 1000, true, 'piece', 'lot', true, null, pg_temp.u(501)),
  (pg_temp.u(404), pg_temp.u(101), 'Drills', 1000, true, 'piece', 'serial', true, 'per_unit', null),
  (pg_temp.u(405), pg_temp.u(101), 'Vases', 1000, true, 'piece', 'none', true, null, null);
insert into public.stock_locations (id, workspace_id, kind, code, name) values
  (pg_temp.u(601), pg_temp.u(101), (select kind from public.stock_locations where workspace_id = pg_temp.u(101) and code = 'MAIN'), 'SHOP', 'Shop');
delete from public.validation_policies where workspace_id in (pg_temp.u(101), pg_temp.u(102));

create function pg_temp.customer(p_company text) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.billing_customer_create_v1(%L, %L::jsonb, ''business'')::text', pg_temp.u(101),
    jsonb_build_object('company', p_company, 'street', '1 rue du Port', 'postal_code', '34120', 'city', 'Pezenas',
                       'country_code', 'FR', 'vat_id', 'FR12345678901')))
$$;
-- brings goods in from the supplier as request r
create function pg_temp.receive(r int, p_item int, p_qty text, p_place text, p_lot text, p_expires date, p_tags text[] default null)
returns text language sql as $$
  select pg_temp.run_as(1, format('select public.stock_move_v1(%L, %L, %L::jsonb, ''receipt'')::text', pg_temp.u(101), pg_temp.u(r),
    jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('item_id', pg_temp.u(p_item), 'quantity', p_qty,
      'from', pg_temp.place('supplier'), 'to', pg_temp.loc(p_place),
      'new_lot', case when p_lot is not null then jsonb_build_object('code', p_lot, 'expires_on', p_expires, 'total_cost_minor', '100') end,
      'units', (select jsonb_agg(jsonb_build_object('tag', x)) from unnest(p_tags) x))))))
$$;
select is((select string_agg(pg_temp.code(x), ',') from unnest(array[
    pg_temp.receive(901, 401, '10', 'MAIN', null, null),
    pg_temp.receive(902, 402, '4', 'MAIN', 'B1', null, array['E280689400000001', 'E280689400000002', 'E280689400000003', 'E280689400000004']),
    pg_temp.receive(903, 402, '1', 'SHOP', 'B2', null, array['E280689400000005']),
    pg_temp.receive(904, 403, '5', 'MAIN', 'T-EARLY', pg_temp.today() + 30),
    pg_temp.receive(905, 403, '5', 'MAIN', 'T-LATE', pg_temp.today() + 90),
    pg_temp.receive(906, 404, '1', 'MAIN', 'D1', null, array['E280689400000009']),
    pg_temp.receive(907, 401, '3', 'SHOP', null, null)]) x),
  'ok,ok,ok,ok,ok,ok,ok', 'fixture: mugs, baskets, teas and a drill are in stock');
do $f$ begin perform set_config('c.a', pg_temp.customer('Picks SARL'), false); end $f$;

create function pg_temp.goods(p_name text, p_item int, p_quantity text) returns jsonb language sql as $$
  select jsonb_build_object('description', p_name, 'quantity', p_quantity, 'unit_price', '10',
    'basis', 'net', 'supply', 'goods', 'item_id', pg_temp.u(p_item), 'base_quantity', '1',
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62'))
$$;
-- saves a draft of [p_order] (null: a new one) for the customer named by the setting [p_customer]; the server's answer
create function pg_temp.save(p_order text, p_customer text, p_lines jsonb, p_header jsonb default null) returns text language sql as $$
  select pg_temp.run_as(1, format(
    $s$select public.save_customer_order_draft_v1(%L, %L, %L, %L, null, null, '', '', %L::jsonb, %L::jsonb)::text$s$,
    pg_temp.u(101), p_order,
    (select r.draft_version from public.customer_order_revisions r where r.order_id = p_order::uuid and r.status = 'draft'),
    current_setting(p_customer), p_lines, p_header))
$$;
create function pg_temp.confirm(p_order text) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.confirm_customer_order_v1(%L, %L, %s, %s)::text', pg_temp.u(101), p_order,
      r.revision, r.draft_version))
    from public.customer_order_revisions r where r.order_id = p_order::uuid and r.status = 'draft'
$$;

-- a confirmed order of [p_lines]; its id
create function pg_temp.order_of(p_lines jsonb) returns text language plpgsql as $f$
declare v text := pg_temp.save(null, 'c.a', p_lines);
begin
  if v not like '{%' then return v; end if;
  v := v::jsonb ->> 'order_id';
  perform pg_temp.confirm(v);
  return v;
end $f$;
create function pg_temp.line(p_order text, p_name text) returns text language sql stable as $$
  select e ->> 'line_id' from public.customer_order_revisions r, jsonb_array_elements(r.lines) e
   where r.order_id = p_order::uuid and e ->> 'description' = p_name order by r.revision desc limit 1
$$;
-- delivers [p_parts] ([{"name", "quantity", "picks"}]) from [p_order] as request r, on a day and from a place when given
create function pg_temp.deliver(p_order text, p_parts jsonb, r int, p_more text default '') returns text language sql as $$
  select pg_temp.run_as(1, format('select public.deliver_goods_v1(%L, ''order'', %L, %L::jsonb, %L%s)::text', pg_temp.u(101), p_order,
    (select jsonb_agg((p - 'name') || jsonb_build_object('line_id', pg_temp.line(p_order, p ->> 'name'))) from jsonb_array_elements(p_parts) p),
    pg_temp.u(r), p_more))
$$;
-- one delivered line as a part
create function pg_temp.part(p_name text, p_quantity text, p_picks jsonb default null) returns jsonb language sql immutable as $$
  select jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('name', p_name, 'quantity', p_quantity, 'picks', p_picks)))
$$;
create function pg_temp.tag(n int) returns jsonb language sql immutable as $$
  select jsonb_build_object('tag', 'e2 80 68 94 00 00 00 0' || n, 'quantity', '1')
$$;
create function pg_temp.lot(p_code text, p_quantity text) returns jsonb language sql stable as $$
  select jsonb_build_object('lot_id', (select id from public.stock_lots where lot_code = p_code and workspace_id = pg_temp.u(101)), 'quantity', p_quantity)
$$;
-- a refusal as its code, and its facts without the line
create function pg_temp.told(p_answer text) returns text language sql immutable as $$
  select case when p_answer like 'ERR ________%{%' or p_answer like 'ERR % {%'
              then split_part(p_answer, ' ', 2) || ' ' || ((substr(p_answer, strpos(p_answer, '{'))::jsonb - 'line_id')::text)
              when p_answer like 'ERR %' then p_answer else 'ok' end
$$;
create function pg_temp.json(p_order text) returns jsonb language sql stable as $$
  select public.customer_order_json(o) from public.customer_orders o where o.id = p_order::uuid
$$;
-- what left of a line, as lot/tag/quantity
create function pg_temp.left_as(p_order text, p_name text) returns text language sql stable as $$
  select string_agg(concat_ws('/', e ->> 'lot', e ->> 'tag', e ->> 'quantity'), ',' order by e ->> 'lot', e ->> 'tag')
    from jsonb_array_elements(pg_temp.json(p_order) -> 'delivered_tracking' -> pg_temp.line(p_order, p_name)) e
$$;

-- ── an item kept piece by piece names every piece ──
do $f$ begin perform set_config('o.a', pg_temp.order_of(jsonb_build_array(
  pg_temp.goods('Baskets', 402, '3'), pg_temp.goods('Teas', 403, '9'), pg_temp.goods('Mugs', 401, '4'),
  pg_temp.goods('Vases', 405, '1'))), false); end $f$;
select is(pg_temp.told(pg_temp.deliver(current_setting('o.a'), pg_temp.part('Baskets', '2'), 1001)),
  'DKJ11 {"named": "0", "needed": "2"}', 'two baskets without a pick are refused');
select is(pg_temp.told(pg_temp.deliver(current_setting('o.a'), pg_temp.part('Baskets', '2', jsonb_build_array(pg_temp.tag(1))), 1002)),
  'DKJ11 {"named": "1", "needed": "2"}', 'and with one');
select is(pg_temp.told(pg_temp.deliver(current_setting('o.a'), pg_temp.part('Baskets', '2', jsonb_build_array(pg_temp.tag(1), pg_temp.tag(2))), 1003)),
  'ok', 'two pieces named are delivered, in part of the line');
select is((select count(*)::int from public.stock_movement_units mu join public.stock_movements m on m.id = mu.movement_id
            where m.item_id = pg_temp.u(402) and m.reason = 'sale'), 2, 'the movements name both');
select is((select string_agg(u.state, ',' order by t.code) from public.stock_tagged_units u join public.stock_tags t on t.piece_id = u.id
            where u.item_id = pg_temp.u(402)), 'sold,sold,in_stock,in_stock,in_stock', 'and the two are sold');

-- ── the same request ──
select is(pg_temp.deliver(current_setting('o.a'), pg_temp.part('Baskets', '2', jsonb_build_array(pg_temp.tag(1), pg_temp.tag(2))), 1003)::jsonb ->> 'replayed',
  'true', 'the same request again answers the same delivery');
select is((select count(*)::int from public.stock_movement_units mu join public.stock_movements m on m.id = mu.movement_id
            where m.item_id = pg_temp.u(402) and m.reason = 'sale'), 2, 'and moves each piece once');
select is(pg_temp.code(pg_temp.deliver(current_setting('o.a'), pg_temp.part('Baskets', '1', jsonb_build_array(pg_temp.tag(3))), 1003)), 'DKG30',
  'the same request with another piece is refused');

-- ── a pick that cannot leave names itself ──
update public.stock_tags set state = 'retired', retired_at = now() where code = 'E280689400000004' and workspace_id = pg_temp.u(101);
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(451), pg_temp.u(102), 'Foreign', 1000, true, 'piece', 'lot', true);
insert into public.stock_lots (id, workspace_id, item_id, lot_code, total_cost_minor, quantity_received)
values (pg_temp.u(701), pg_temp.u(102), pg_temp.u(451), 'FOREIGN', 100, 1);
insert into public.stock_tags (workspace_id, code, tag_kind, owner_kind, item_id, lot_id)
values (pg_temp.u(102), 'E2806894000000AA', public.stock_tag_kind('E2806894000000AA'), 'lot', pg_temp.u(451), pg_temp.u(701));
select is(pg_temp.told(pg_temp.deliver(current_setting('o.a'), pg_temp.part('Baskets', '1', x.picks), 1010)), x.answer, x.says)
  from (values
    (1, jsonb_build_array(pg_temp.tag(1)), 'DKJ10 {"pick": 1, "reason": "gone"}', 'a piece that is sold'),
    (2, jsonb_build_array(pg_temp.tag(9)), 'DKJ10 {"pick": 1, "reason": "other_item"}', 'a piece of another item'),
    (3, jsonb_build_array(pg_temp.tag(3), pg_temp.tag(3)), 'DKJ10 {"pick": 2, "reason": "twice"}', 'the same piece twice'),
    (4, jsonb_build_array(pg_temp.tag(4)), 'DKJ10 {"pick": 1, "reason": "retired"}', 'a retired tag'),
    (5, jsonb_build_array(pg_temp.tag(7)), 'DKJ10 {"pick": 1, "reason": "unknown"}', 'an unknown tag'),
    (6, '[{"tag": "E2806894000000AA"}]'::jsonb, 'DKJ10 {"pick": 1, "reason": "unknown"}', 'a tag of another business is unknown here'),
    (7, jsonb_build_array(pg_temp.tag(5)), 'DKJ10 {"pick": 1, "place": "SHOP", "reason": "elsewhere"}', 'a piece in another place names the place'),
    (8, jsonb_build_array(pg_temp.lot('B1', '1')), 'DKJ10 {"pick": 1, "reason": "needs_piece"}', 'a lot where a piece is needed'),
    (9, '[{"quantity": "1"}]'::jsonb, 'DKJ10 {"pick": 1, "reason": "malformed"}', 'a pick that names nothing')
  ) x (n, picks, answer, says) order by x.n;
select is(pg_temp.told(pg_temp.deliver(current_setting('o.a'), pg_temp.part('Mugs', '1', jsonb_build_array(pg_temp.lot('T-LATE', '1'))), 1011)),
  'DKJ10 {"pick": 1, "reason": "untracked"}', 'a pick on an item that is not tracked');
select is(pg_temp.told(pg_temp.deliver(current_setting('o.a'), pg_temp.part('Teas', '1',
    jsonb_build_array(jsonb_build_object('lot_id', pg_temp.u(701), 'quantity', '1'))), 1012)),
  'DKJ10 {"pick": 1, "reason": "unknown"}', 'a lot of another business is unknown here');
-- past its day neither a lot nor a piece of it leaves, and the pick is named
update public.stock_lots set expires_on = pg_temp.today() - 1 where workspace_id = pg_temp.u(101) and lot_code in ('B1', 'T-LATE');
select is(pg_temp.told(pg_temp.deliver(current_setting('o.a'), pg_temp.part('Teas', '1', jsonb_build_array(pg_temp.lot('T-LATE', '1'))), 1091)),
  'DKJ10 {"pick": 1, "reason": "expired"}', 'a lot past its day');
select is(pg_temp.told(pg_temp.deliver(current_setting('o.a'), pg_temp.part('Baskets', '1', jsonb_build_array(pg_temp.tag(3))), 1092)),
  'DKJ10 {"pick": 1, "reason": "expired"}', 'a piece of a lot past its day');
update public.stock_lots set expires_on = case lot_code when 'T-LATE' then pg_temp.today() + 90 end
 where workspace_id = pg_temp.u(101) and lot_code in ('B1', 'T-LATE');

-- ── lots ──
select is(pg_temp.told(pg_temp.deliver(current_setting('o.a'), pg_temp.part('Teas', '1'), 1020)), 'ok', 'teas without a pick leave');
select is(pg_temp.left_as(current_setting('o.a'), 'Teas'), 'T-EARLY/1', 'from the lot that expires first');
select is(pg_temp.told(pg_temp.deliver(current_setting('o.a'), pg_temp.part('Teas', '1', jsonb_build_array(pg_temp.lot('T-LATE', '1'))), 1021)),
  'ok', 'with a pick');
select is(pg_temp.left_as(current_setting('o.a'), 'Teas'), 'T-EARLY/1,T-LATE/1', 'that lot leaves');
select is(pg_temp.told(pg_temp.deliver(current_setting('o.a'), pg_temp.part('Teas', '4',
    jsonb_build_array(pg_temp.lot('T-EARLY', '1'), pg_temp.lot('T-LATE', '3'))), 1022)), 'ok', 'one line from two lots');
select is((select string_agg(e ->> 'lot' || '/' || (e ->> 'quantity'), ',' order by e ->> 'lot')
             from jsonb_array_elements(pg_temp.json(current_setting('o.a')) -> 'delivered_tracking' -> pg_temp.line(current_setting('o.a'), 'Teas')) e
            where e ->> 'delivery_id' = (select id::text from public.goods_deliveries where request_id = pg_temp.u(1022))),
  'T-EARLY/1,T-LATE/3', 'both are told with their quantity');
select is(pg_temp.told(pg_temp.deliver(current_setting('o.a'), pg_temp.part('Teas', '3', jsonb_build_array(pg_temp.lot('T-LATE', '2'))), 1023)),
  'DKJ11 {"named": "2", "needed": "3"}', 'lots that name less than the line delivers are refused');
select matches(pg_temp.deliver(current_setting('o.a'), pg_temp.part('Teas', '2', jsonb_build_array(pg_temp.lot('T-LATE', '2'))), 1024),
  '^ERR DKG03 .*"place": "MAIN"', 'more than the lot holds is refused with its place, and not filled up from another lot');

-- ── two deliveries list each piece with its own ──
select is(pg_temp.told(pg_temp.deliver(current_setting('o.a'), pg_temp.part('Baskets', '1', jsonb_build_array(pg_temp.tag(3))), 1030)), 'ok', 'the third basket');
select is((select count(distinct e ->> 'delivery_id') || '/' || count(distinct e ->> 'piece_id')
             from jsonb_array_elements(pg_temp.json(current_setting('o.a')) -> 'delivered_tracking' -> pg_temp.line(current_setting('o.a'), 'Baskets')) e),
  '2/3', 'three pieces in two deliveries');

-- ── how a line is tracked, frozen ──
create function pg_temp.tracked(p_order text, p_name text) returns text language sql stable as $$
  select concat_ws('|', r #>> array['line_tracking', pg_temp.line(p_order, p_name), 'mode'], r #>> array['line_tracking', pg_temp.line(p_order, p_name), 'source'],
                   r #>> array['line_tracking', pg_temp.line(p_order, p_name), 'group'], r ->> 'line_tracking_frozen')
    from (select pg_temp.json(p_order) #> '{revisions,0}' as r) x
$$;
select is(pg_temp.tracked(current_setting('o.a'), 'Teas'), 'lot|group|Tea group|true', 'a mode of the group names the group');
select is(pg_temp.tracked(current_setting('o.a'), 'Baskets'), 'serial|item|true', 'a mode of the item says so');
do $f$ begin perform set_config('o.d', pg_temp.save(null, 'c.a', jsonb_build_array(pg_temp.goods('Vases', 405, '1')))::jsonb ->> 'order_id', false); end $f$;
update public.services set tracking = 'lot' where id = pg_temp.u(405);
select is(pg_temp.tracked(current_setting('o.a'), 'Vases'), 'none|item|true', 'the item changed later: the confirmed order stays');
select is(pg_temp.tracked(current_setting('o.d'), 'Vases'), 'lot|item|false', 'a draft says what the item says today');

-- ── the day and the place ──
alter table public.customer_order_revisions disable trigger user;
update public.customer_order_revisions set confirmed_at = now() - interval '10 days' where order_id = current_setting('o.a')::uuid;
alter table public.customer_order_revisions enable trigger user;
select is(pg_temp.told(pg_temp.deliver(current_setting('o.a'), pg_temp.part('Mugs', '1'), 1040, format(', %L::date', pg_temp.today() + 1))),
  'DKJ12 ' || jsonb_build_object('day', pg_temp.today() + 1, 'reason', 'future', 'since', pg_temp.today() - 10)::text, 'tomorrow is refused');
select matches(pg_temp.deliver(current_setting('o.a'), pg_temp.part('Mugs', '1'), 1041, format(', %L::date', pg_temp.today() - 11)),
  '^ERR DKJ12 .*"before"', 'and a day before the order was confirmed');
select is(pg_temp.deliver(current_setting('o.a'), pg_temp.part('Mugs', '1'), 1042, format(', %L::date, %L::uuid', pg_temp.today() - 3, pg_temp.u(601)))::jsonb ->> 'delivered_on',
  (pg_temp.today() - 3)::text, 'a day in the past, from the shop');
select is((select l.code || '/' || (m.occurred_at = now()) from public.goods_deliveries d join public.goods_delivery_lines gl on gl.delivery_id = d.id
             join public.goods_delivery_movements gm on gm.delivery_line_id = gl.id join public.stock_movements m on m.id = gm.movement_id
             join public.stock_locations l on l.id = m.from_location_id where d.request_id = pg_temp.u(1042)),
  'SHOP/true', 'the movement leaves the shop at the moment it was entered');
select matches(pg_temp.deliver(current_setting('o.a'), pg_temp.part('Mugs', '3'), 1043, format(', null, %L::uuid', pg_temp.u(601))),
  '^ERR DKG03 .*"place": "Shop"', 'too little in the shop is refused with its name, though the main place has enough');
select is(pg_temp.deliver(current_setting('o.a'), pg_temp.part('Mugs', '1'), 1044, format(', null, %L::uuid', pg_temp.place('customer'))),
  'ERR DKJ13 ' || (select code from public.stock_locations where id = pg_temp.place('customer')), 'goods do not leave from a place of the customers');
select is(pg_temp.told(pg_temp.deliver(current_setting('o.a'), pg_temp.part('Mugs', '1'), 1045)), 'ok', 'without both');
select is((select d.delivered_on = pg_temp.today() and l.code = 'MAIN' from public.goods_deliveries d join public.goods_delivery_lines gl on gl.delivery_id = d.id
             join public.goods_delivery_movements gm on gm.delivery_line_id = gl.id join public.stock_movements m on m.id = gm.movement_id
             join public.stock_locations l on l.id = m.from_location_id where d.request_id = pg_temp.u(1045)),
  true, 'it is today, from the sale place');

-- ── what the sheet reads ──
create function pg_temp.facts(n int, p_order text) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.goods_delivery_facts_v1(%L, ''order'', %L)::text', pg_temp.u(101), p_order))
$$;
select is((select string_agg(p ->> 'code', ',' order by p ->> 'code') || '|' || (v #>> '{sale_place,code}') || '|' || (v ->> 'since')
             from (select pg_temp.facts(1, current_setting('o.a'))::jsonb v) f, jsonb_array_elements(v -> 'places') p group by v),
  'MAIN,SHOP|MAIN|' || (pg_temp.today() - 10), 'the places that hold the goods, the sale place and the first day');
select is(pg_temp.facts(1, current_setting('o.a'))::jsonb #>> array['lines', pg_temp.line(current_setting('o.a'), 'Baskets'), 'by_piece'], 'true', 'the baskets are read piece by piece');
select is(pg_temp.facts(1, current_setting('o.a'))::jsonb -> 'lines' ? pg_temp.line(current_setting('o.a'), 'Mugs'), false, 'the mugs have nothing to scan');
select is(pg_temp.code(pg_temp.facts(2, current_setting('o.a'))), 'DKN01', 'a member without the right reads nothing');
select is(pg_temp.code(pg_temp.facts(4, current_setting('o.a'))), 'DKN01', 'nor does the owner of another business');

-- ── a quote and an invoice take picks too ──
create function pg_temp.from_source(p_kind text, p_id text, p_line text, p_quantity text, p_picks jsonb, r int, p_more text default '') returns text language sql as $$
  select pg_temp.run_as(1, format('select public.deliver_goods_v1(%L, %L, %L, %L::jsonb, %L%s)::text', pg_temp.u(101), p_kind, p_id,
    jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('line_id', p_line, 'quantity', p_quantity, 'picks', p_picks))), pg_temp.u(r), p_more))
$$;
do $f$
declare v_q text; v_v text;
begin
  v_q := pg_temp.run_as(1, format('select public.save_customer_quote_draft_v1(%L, null, null, %L, %L, null, '''', '''', '''', %L::jsonb, null)::text',
    pg_temp.u(101), current_setting('c.a'), pg_temp.today(), jsonb_build_array(pg_temp.goods('Drills', 404, '1'))));
  v_q := v_q::jsonb ->> 'quote_id';
  perform pg_temp.run_as(1, format('select public.send_customer_quote_v1(%L, %L, 1, %s)::text', pg_temp.u(101), v_q,
    (select draft_version from public.customer_quote_revisions where quote_id = v_q::uuid and revision = 1)));
  perform pg_temp.run_as(1, format($s$select public.record_customer_quote_decision_v1(%L, %L, 1, 'accepted', %L, 'email', 'mail')::text$s$,
    pg_temp.u(101), v_q, pg_temp.today()));
  perform set_config('q.a', v_q, false);
  perform set_config('q.l', (select r.lines #>> '{0,line_id}' from public.customer_quote_revisions r where r.quote_id = v_q::uuid), false);
  perform set_config('o.i', pg_temp.order_of(jsonb_build_array(pg_temp.goods('Teas', 403, '2'))), false);
  perform pg_temp.run_as(1, format('select public.prepare_order_invoice_v1(%L, %L, %L, %L)::text', pg_temp.u(101), current_setting('o.i'),
    pg_temp.today(), pg_temp.today() + 30));
  v_v := pg_temp.run_as(1, format('select public.invoice_customer_order_v1(%L, %L, %s, %L)::text', pg_temp.u(101), current_setting('o.i'),
    (select revision from public.standalone_invoice_drafts where origin_order_id = current_setting('o.i')::uuid), pg_temp.u(1050)));
  if v_v like 'ERR%' then raise exception 'the invoice was refused: %', v_v; end if;
  perform set_config('i.a', v_v::jsonb ->> 'invoice_id', false);
end $f$;
select is(pg_temp.told(pg_temp.from_source('quote', current_setting('q.a'), current_setting('q.l'), '1', null, 1051)),
  'DKJ11 {"named": "0", "needed": "1"}', 'a quote: a drill without its piece is refused');
select matches(pg_temp.from_source('quote', current_setting('q.a'), current_setting('q.l'), '1', jsonb_build_array(pg_temp.tag(9)), 1052,
  format(', %L::date', pg_temp.today() - 1)), '^ERR DKJ12 .*"before"', 'and on a day before the quote was accepted');
select is(pg_temp.told(pg_temp.from_source('quote', current_setting('q.a'), current_setting('q.l'), '1', jsonb_build_array(pg_temp.tag(9)), 1053)),
  'ok', 'with its piece it leaves');
select is(pg_temp.told(pg_temp.from_source('invoice', current_setting('i.a'), pg_temp.line(current_setting('o.i'), 'Teas'), '1',
  jsonb_build_array(pg_temp.lot('T-LATE', '1')), 1054)), 'ok', 'an invoice: the lot named leaves');
select is(pg_temp.left_as(current_setting('o.i'), 'Teas'), 'T-LATE/1', 'and its order tells it');
-- a line of an invoice that names its lot keeps it
alter table public.invoices disable trigger user;
update public.invoices set lines = (select jsonb_agg(e || jsonb_build_object('stock', coalesce(e -> 'stock', '{}'::jsonb)
    || jsonb_build_object('lot_id', (select id from public.stock_lots where lot_code = 'T-EARLY' and workspace_id = pg_temp.u(101)))))
  from jsonb_array_elements(lines) e) where id = current_setting('i.a')::uuid;
alter table public.invoices enable trigger user;
select is(pg_temp.told(pg_temp.from_source('invoice', current_setting('i.a'), pg_temp.line(current_setting('o.i'), 'Teas'), '1',
  jsonb_build_array(pg_temp.lot('T-LATE', '1')), 1055)), 'DKJ10 {"pick": 1, "reason": "names_its_own"}', 'another lot than the line names is refused');
select is(pg_temp.told(pg_temp.from_source('invoice', current_setting('i.a'), pg_temp.line(current_setting('o.i'), 'Teas'), '1',
  jsonb_build_array(pg_temp.lot('T-EARLY', '1')), 1056)), 'ok', 'the same lot is taken');

-- ── an item that is not kept piece by piece any more takes no piece, and what is named never turns into something else ──
do $f$ begin
  perform pg_temp.receive(908, 402, '4', 'MAIN', 'B3', null, array['E280689400000011', 'E280689400000012', 'E280689400000013', 'E280689400000014']);
  perform set_config('o.p', pg_temp.order_of(jsonb_build_array(pg_temp.goods('Baskets', 402, '3'), pg_temp.goods('Teas', 403, '2'))), false);
end $f$;
-- the piece of a tag, named by its id
create function pg_temp.piece(p_tag text) returns jsonb language sql stable as $$
  select jsonb_build_object('piece_id', piece_id) from public.stock_tags where code = p_tag and workspace_id = pg_temp.u(101)
$$;
-- what is recorded of the order: its delivered lines and all sales of the two items
create function pg_temp.recorded() returns text language sql stable as $$
  select (select count(*) from public.goods_delivery_lines gl join public.goods_deliveries d on d.id = gl.delivery_id
           where d.source_id = current_setting('o.p')::uuid) || '/' ||
         (select count(*) from public.stock_movements where item_id in (pg_temp.u(402), pg_temp.u(403)) and reason = 'sale')
$$;
do $f$ begin perform set_config('n.before', pg_temp.recorded(), false); end $f$;
update public.workspaces set feature_flags = feature_flags || '{"stockTags": false}' where id = pg_temp.u(101);
select is(pg_temp.told(pg_temp.deliver(current_setting('o.p'), pg_temp.part('Baskets', '3',
    jsonb_build_array(pg_temp.piece('E280689400000011'), pg_temp.lot('B3', '2'))), 1060)),
  'DKJ10 {"pick": 1, "reason": "no_pieces"}', 'tags switched off: a piece beside a lot is refused');
select is(pg_temp.told(pg_temp.deliver(current_setting('o.p'), pg_temp.part('Baskets', '2',
    jsonb_build_array(pg_temp.piece('E280689400000011'), pg_temp.piece('E280689400000012'))), 1061)),
  'DKJ10 {"pick": 1, "reason": "no_pieces"}', 'and pieces alone');
select is(pg_temp.told(pg_temp.deliver(current_setting('o.p'), pg_temp.part('Baskets', '1', '[{"tag": "E280689400000011"}]'), 1062)),
  'DKJ10 {"pick": 1, "reason": "unknown"}', 'a tag names nothing while tags are switched off');
update public.workspaces set feature_flags = feature_flags || '{"stockTags": true}' where id = pg_temp.u(101);
update public.services set tag_mode = null where id = pg_temp.u(402);
select is(pg_temp.told(pg_temp.deliver(current_setting('o.p'), pg_temp.part('Baskets', '1', '[{"tag": "E280689400000011"}]'), 1063)),
  'DKJ10 {"pick": 1, "reason": "no_pieces"}', 'the tag of a piece, once the item is not tagged by the piece');
select is(pg_temp.recorded(), current_setting('n.before'), 'no line and no movement is recorded');
-- the command holds by itself, whatever the reading of the picks answers
create or replace function public.goods_delivery_pick_parts(p_workspace_id uuid, p_item public.services, p_variant uuid, p_from uuid,
  p_unit text, p_quantity numeric, p_picks jsonb, p_line_id uuid) returns jsonb language sql stable as $$
  select case when p_quantity = 2 then jsonb_build_array(jsonb_build_object('lot_id', p_picks #>> '{0,lot_id}', 'quantity', '1', 'unit', p_unit)) end
$$;
select is(pg_temp.told(pg_temp.deliver(current_setting('o.p'), pg_temp.part('Teas', '2', jsonb_build_array(pg_temp.lot('T-EARLY', '2'))), 1064)),
  'DKJ11 {"named": "1", "needed": "2"}', 'less moved than the line says: the delivery is refused');
select is(pg_temp.told(pg_temp.deliver(current_setting('o.p'), pg_temp.part('Teas', '1', jsonb_build_array(pg_temp.lot('T-EARLY', '1'))), 1065)),
  'DKJ10 {"pick": 1, "reason": "malformed"}', 'picks that lead to nothing are refused, and the first lot to expire stays');
select is(pg_temp.recorded(), current_setting('n.before'), 'again nothing is recorded');

-- ── with deliveries switched off nothing new is said ──
update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": false}' where id = pg_temp.u(101);
select is((pg_temp.json(current_setting('o.a')) ? 'delivered_tracking') or (pg_temp.json(current_setting('o.a')) #> '{revisions,0}' ? 'line_tracking'),
  false, 'switched off, the order says as much as before');
select * from finish();
rollback;
