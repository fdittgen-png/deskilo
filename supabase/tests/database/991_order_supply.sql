-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What an order still needs and who can bring it (order_supply_v1). Twelve mugs ordered with four on hand and nothing
-- coming are 4 and 8. What is on its way and what other orders were promised are counted, two lines of one item share,
-- and a draft says what the confirmed order says. Whoever buys sees the recorded offers with their day and their total;
-- a seller without that right sees the figures alone. The purchase draft takes the article that was chosen, and what a
-- draft holds is told and offered no more. Nothing is written by asking. Rolled back.
begin;
select plan(62);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00054060' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.today() returns date language sql stable security definer as $$
  select public.workspace_today(pg_temp.u(101))
$$;
-- what user n gets for a statement: its answer, or the refusal with its code
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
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
create function pg_temp.place(p_kind text) returns uuid language sql stable as $f$
  select id from public.stock_locations where workspace_id = pg_temp.u(101) and kind = p_kind order by created_datetime limit 1
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'ordersupply' || n || '@example.test', '', now(), now(), now() from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
select pg_temp.u(w), 'Order supply ' || w, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(o),
       '{"moneyTab": true, "invoicing": true, "standaloneInvoicing": true, "customerQuotes": true, "services": true,
         "stockManagement": true, "stockTakeOut": true, "stockReorder": true, "goodsDelivery": true, "billingCustomers": true,
         "salesOrders": true, "purchases": true, "purchaseOrders": true, "supplyExpenses": true,
         "supplierContacts": true}'::jsonb,
       '{"admin": ["viewFinances"], "member": ["viewFinances", "viewStock"]}'::jsonb,
       'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
       '4 avenue de Castelnau, 34120 Pézenas'
  from (values (101, 1), (102, 5)) x (w, o);
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now() where id in (pg_temp.u(101), pg_temp.u(102));
-- 1 owns the business, 2 sells and sees the stock, 3 is the customer, 4 reads orders but no stock, 5 owns another business
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, true, 'active', '2026-01-01'),
  (pg_temp.u(205), pg_temp.u(102), pg_temp.u(5), true, true, 'active', '2026-01-01');
update public.profiles set display_name = 'Ana Martin', company = 'Martin SAS', street = '1 rue X',
       postal_code = '75001', city = 'Paris', country_code = 'FR', legal_id = '12345678900012'
 where id = pg_temp.u(3);
insert into public.vat_rates (workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01');
delete from public.validation_policies where workspace_id = pg_temp.u(101);
-- one item per case, counted in pieces
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable)
select pg_temp.u(400 + n), pg_temp.u(101), 'Item ' || n, 1000, true, 'piece', 'none', true from generate_series(1, 20) n;
insert into public.workspace_units (workspace_id, code, label, dimension, factor_num, factor_den)
values (pg_temp.u(101), 'carton', 'Carton', 'count', 1, 1);
insert into public.suppliers (id, workspace_id, supplier_number, name, order_lead_days) values
  (pg_temp.u(301), pg_temp.u(101), 'S-1', 'Supplier A', null),
  (pg_temp.u(302), pg_temp.u(101), 'S-2', 'Supplier B', null),
  (pg_temp.u(303), pg_temp.u(101), 'S-3', 'Supplier C', 9);

-- puts goods of item n on hand
create function pg_temp.have(n int, p_quantity text) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.stock_move_v1(%L, %L, %L::jsonb, %L)::text', pg_temp.u(101), gen_random_uuid(),
    jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(400 + n), 'quantity', p_quantity,
      'from', pg_temp.place('supplier'), 'to', (select id from public.stock_locations where workspace_id = pg_temp.u(101) and code = 'MAIN'))),
    'receipt'))
$$;
-- a purchase order for item n; its id
create function pg_temp.coming(n int, p_quantity numeric, p_day date, p_state text default 'sent', p_unit text default 'piece')
returns uuid language plpgsql as $f$
declare v_id uuid := gen_random_uuid();
begin
  insert into public.purchase_orders (id, workspace_id, year, number, supplier_id, currency, created_by_member_id, expected_on)
  values (v_id, pg_temp.u(101), 2026, (select 900 + count(*) from public.purchase_orders), pg_temp.u(301), 'EUR', pg_temp.u(201), p_day);
  insert into public.purchase_order_lines (workspace_id, order_id, line_no, service_id, description, quantity, unit, unit_price_cents)
  values (pg_temp.u(101), v_id, 1, pg_temp.u(400 + n), 'Item', p_quantity, p_unit, 0);
  if p_state <> 'draft' then
    update public.purchase_orders set state = p_state, sent_at = now(), sent_via = 'print' where id = v_id;
  end if;
  return v_id;
end $f$;
-- a goods line of an order
create function pg_temp.line(n int, p_quantity text, p_unit text default 'piece', p_wanted date default null) returns jsonb language sql as $$
  select jsonb_strip_nulls(jsonb_build_object('description', 'Item ' || n, 'quantity', p_quantity, 'unit_price', '45', 'basis', 'net',
    'supply', 'goods', 'item_id', pg_temp.u(400 + n), 'base_quantity', '1', 'requested_on', p_wanted,
    'unit', jsonb_build_object('code', p_unit, 'label', p_unit, 'un_ece_code', 'C62')))
$$;
-- an order of these lines, confirmed when asked; its id
create function pg_temp.order_of(p_lines jsonb, p_confirm boolean, p_wanted date default null) returns uuid language plpgsql as $f$
declare v text; v_o uuid;
begin
  v := pg_temp.run_as(1, format($s$select public.save_customer_order_draft_v1(%L, null, null, %L, null, %L, '', 'Mugs', %L::jsonb)::text$s$,
    pg_temp.u(101), pg_temp.u(203), p_wanted, p_lines));
  if v like 'ERR %' then raise exception 'fixture order: %', v; end if;
  v_o := (v::jsonb ->> 'order_id')::uuid;
  if p_confirm then
    v := pg_temp.run_as(1, format('select public.confirm_customer_order_v1(%L, %L, 1, 1)::text', pg_temp.u(101), v_o));
    if v like 'ERR %' then raise exception 'fixture confirmation: %', v; end if;
  end if;
  return v_o;
end $f$;
-- the whole answer about an order, as user n asks it of business w
create function pg_temp.supply(n int, p_order uuid, w int default 101) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.order_supply_v1(%L, %L)::text', pg_temp.u(w), p_order))
$$;
-- the figures of each line in words: left = available + on its way + needed
create function pg_temp.says(p_order uuid, n int default 1) returns text language sql as $$
  select string_agg(format('%s = %s + %s + %s', l ->> 'left', l ->> 'available', l ->> 'on_order', l ->> 'needed'), ', ' order by i)
    from jsonb_array_elements(pg_temp.supply(n, p_order)::jsonb -> 'lines') with ordinality x (l, i)
$$;
-- what of each line stands in purchase drafts, and the one draft the order may be sent to
create function pg_temp.drafted(p_order uuid, n int default 1) returns text language sql as $$
  select string_agg(coalesce(l ->> 'in_drafts', 'unknown'), ', ' order by i) || ' ' || coalesce(min(a.s ->> 'draft_id'), 'none')
    from (select pg_temp.supply(n, p_order)::jsonb as s) a, jsonb_array_elements(a.s -> 'lines') with ordinality x (l, i)
$$;
-- the offers of the first line
create function pg_temp.offers(p_order uuid) returns jsonb language sql as $$
  select pg_temp.supply(1, p_order)::jsonb #> '{lines,0,offers}'
$$;
-- the offers of the first line in words: supplier, quantity, unit, total, currency, days late
create function pg_temp.offered(p_order uuid) returns text language sql as $$
  select string_agg(format('%s %s %s %s %s %s', o ->> 'supplier_name', coalesce(o ->> 'quantity', '-'), o ->> 'purchase_unit',
           coalesce(o ->> 'total_cents', '-'), coalesce(o ->> 'currency', '-'), coalesce(o ->> 'days_late', '-')), ', ' order by i)
    from jsonb_array_elements(pg_temp.offers(p_order)) with ordinality x (o, i)
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── what is there, on its way and still needed ──
do $$ begin
  perform pg_temp.have(1, '4');
  perform set_config('t.o1', pg_temp.order_of(jsonb_build_array(pg_temp.line(1, '12')), true, pg_temp.today() + 4)::text, false);
  perform set_config('t.d1', pg_temp.order_of(jsonb_build_array(pg_temp.line(2, '12')), false, pg_temp.today() + 4)::text, false);
end $$;
select is(pg_temp.says(current_setting('t.o1')::uuid), '12 = 4 + 0 + 8', '12 ordered, 4 on hand, nothing coming: 4 are there, 8 are needed');
select is(pg_temp.supply(1, current_setting('t.o1')::uuid)::jsonb #>> '{lines,0,unit}', 'piece', 'the figures are in the unit of the stock');
select is(pg_temp.supply(1, current_setting('t.o1')::uuid)::jsonb #>> '{lines,0,item_id}', pg_temp.u(401)::text, 'the line names its item');
select is(pg_temp.supply(1, current_setting('t.o1')::uuid)::jsonb #> '{lines,0,expected_on}', 'null'::jsonb, 'nothing is on order, so no day is told');
select is(pg_temp.supply(1, current_setting('t.o1')::uuid)::jsonb #>> '{lines,0,line_id}',
  (select r.lines #>> '{0,line_id}' from public.customer_order_revisions r where r.order_id = current_setting('t.o1')::uuid and r.status = 'confirmed'),
  'the line is the line of the order');
select is(pg_temp.drafted(current_setting('t.o1')::uuid), '0 none', 'and nothing stands in a purchase draft');

do $$ begin
  perform pg_temp.coming(1, 3, pg_temp.today() + 6);
  perform pg_temp.coming(1, 50, pg_temp.today() + 1, 'draft');
end $$;
select is(pg_temp.says(current_setting('t.o1')::uuid), '12 = 4 + 3 + 5', 'three on order leave 5 to get, and a purchase draft brings nothing');
select is(pg_temp.supply(1, current_setting('t.o1')::uuid)::jsonb #>> '{lines,0,expected_on}', (pg_temp.today() + 6)::text, 'the day of what is on order');

do $$ begin
  perform pg_temp.have(2, '4');
end $$;
select is(pg_temp.says(current_setting('t.d1')::uuid), '12 = 4 + 0 + 8', 'a draft order says what it would need');
do $$ begin
  perform pg_temp.run_as(1, format('select public.confirm_customer_order_v1(%L, %L, 1, 1)::text', pg_temp.u(101), current_setting('t.d1')));
end $$;
select is((select status from public.customer_orders where id = current_setting('t.d1')::uuid) || ' ' || pg_temp.says(current_setting('t.d1')::uuid),
  'confirmed 12 = 4 + 0 + 8', 'and the same once it is confirmed');

-- what other orders were promised comes off, first off the shelf and then off what is on its way
do $$ begin
  perform pg_temp.have(3, '10');
  perform pg_temp.order_of(jsonb_build_array(pg_temp.line(3, '7')), true);
  perform set_config('t.o3', pg_temp.order_of(jsonb_build_array(pg_temp.line(3, '5')), true)::text, false);
  perform pg_temp.have(4, '4');
  perform pg_temp.coming(4, 10, null);
  perform pg_temp.order_of(jsonb_build_array(pg_temp.line(4, '6')), true);
  perform set_config('t.o4', pg_temp.order_of(jsonb_build_array(pg_temp.line(4, '12')), true)::text, false);
end $$;
select is(pg_temp.says(current_setting('t.o3')::uuid), '5 = 3 + 0 + 2', 'the promise to another order is taken off what is there');
select is(pg_temp.says(current_setting('t.o4')::uuid), '12 = 0 + 8 + 4', 'and off what is on its way where the shelf does not cover it');
select is(pg_temp.supply(1, current_setting('t.o4')::uuid)::jsonb #> '{lines,0,expected_on}', 'null'::jsonb, 'an order without a day names none');

-- two lines of one item
do $$ begin
  perform pg_temp.have(5, '6');
  perform pg_temp.coming(5, 3, pg_temp.today() + 2);
  perform set_config('t.o5', pg_temp.order_of(jsonb_build_array(pg_temp.line(5, '4'), pg_temp.line(5, '8')), true)::text, false);
end $$;
select is(pg_temp.says(current_setting('t.o5')::uuid), '4 = 4 + 0 + 0, 8 = 2 + 3 + 3', 'two lines of one item share what is there, in their order');

-- a part is delivered
do $$ begin
  perform pg_temp.have(6, '5');
  perform set_config('t.o6', pg_temp.order_of(jsonb_build_array(pg_temp.line(6, '12')), true)::text, false);
  perform set_config('t.delivered', pg_temp.run_as(1, format('select public.deliver_goods_v1(%L, %L, %L, %L::jsonb, %L)::text', pg_temp.u(101), 'order',
    current_setting('t.o6'), jsonb_build_array(jsonb_build_object('line_id',
      (select r.lines #>> '{0,line_id}' from public.customer_order_revisions r where r.order_id = current_setting('t.o6')::uuid and r.status = 'confirmed'),
      'quantity', '3')), pg_temp.u(951))), false);
end $$;
select is(pg_temp.says(current_setting('t.o6')::uuid), '9 = 2 + 0 + 7', 'what was delivered is needed no more');

-- a unit nobody can convert
do $$ begin
  perform pg_temp.have(7, '5');
  perform set_config('t.o7', pg_temp.order_of(jsonb_build_array(pg_temp.line(7, '2', 'crate')), false)::text, false);
  perform pg_temp.have(8, '5');
  perform pg_temp.coming(8, 2, null, 'sent', 'crate');
  perform set_config('t.o8', pg_temp.order_of(jsonb_build_array(pg_temp.line(8, '9')), true)::text, false);
  perform pg_temp.have(9, '5');
  perform pg_temp.coming(9, 2, null, 'draft', 'crate');
  perform set_config('t.o9', pg_temp.order_of(jsonb_build_array(pg_temp.line(9, '9')), true)::text, false);
end $$;
select is((pg_temp.supply(1, current_setting('t.o7')::uuid)::jsonb #> '{lines,0}') - 'line_id' - 'item_id',
  '{"variant_id": null, "unit": "crate", "left": "2", "available": null, "on_order": null, "expected_on": null, "needed": null, "in_drafts": null,
    "unread": true}'::jsonb,
  'a unit that cannot be read: only what is left is told, in the unit of the line');
select is(pg_temp.supply(1, current_setting('t.o8')::uuid)::jsonb #>> '{lines,0,unread}', 'true', 'goods on their way in such a unit make the figures unknown too');
select is(pg_temp.says(current_setting('t.o9')::uuid), '9 = 5 + 0 + 4', 'a purchase draft in such a unit hides no figure');
select is(pg_temp.drafted(current_setting('t.o9')::uuid), '0 none', 'and adds nothing to what stands in drafts');

-- ── who can bring it ──
create function pg_temp.article(n int, p_supplier int, p_item int, p_price bigint, p_lead int, p_currency text default 'EUR',
  p_preferred boolean default false, p_min numeric default null, p_multiple numeric default null, p_unit text default null)
returns void language sql as $$
  insert into public.supplier_item_mappings (id, workspace_id, supplier_id, item_id, article_ref, purchase_unit, active, preferred,
    net_price_cents, price_currency, min_order_quantity, order_multiple, lead_days)
  values (pg_temp.u(600 + n), pg_temp.u(101), pg_temp.u(300 + p_supplier), pg_temp.u(400 + p_item), 'ART-' || n, p_unit, true, p_preferred,
    p_price, case when p_price is not null then p_currency end, p_min, p_multiple, p_lead)
$$;
do $$ begin
  perform pg_temp.have(10, '4');
  perform pg_temp.article(1, 1, 10, 2500, 2, p_preferred => true);
  perform pg_temp.article(2, 2, 10, 2300, 7);
  perform set_config('t.o10', pg_temp.order_of(jsonb_build_array(pg_temp.line(10, '12')), true, pg_temp.today() + 4)::text, false);
end $$;
select is(pg_temp.offered(current_setting('t.o10')::uuid), 'Supplier A 8 piece 20000 EUR -2, Supplier B 8 piece 18400 EUR 3',
  'A brings 8 in 2 days for 200.00, B in 7 days for 184.00, which is 3 days late for a wish in 4 days');
select is(pg_temp.offers(current_setting('t.o10')::uuid) -> 1, jsonb_build_object('mapping_id', pg_temp.u(602), 'supplier_id', pg_temp.u(302),
  'supplier_name', 'Supplier B', 'article_ref', 'ART-2', 'preferred', false, 'quantity', '8', 'purchase_unit', 'piece', 'unit_price_cents', 2300,
  'total_cents', 18400, 'currency', 'EUR', 'arrives_on', pg_temp.today() + 7, 'days_late', 3), 'an offer says all of this');

-- an order without a day of its own may name one per line; the preferred article stays first, however late
do $$ begin
  perform pg_temp.article(3, 1, 11, 1000, 1);
  perform pg_temp.article(4, 2, 11, 1000, 9, p_preferred => true);
  perform pg_temp.article(5, 3, 11, 1000, 1);
  perform set_config('t.o11', pg_temp.order_of(jsonb_build_array(pg_temp.line(11, '1', p_wanted => pg_temp.today() + 8)), true)::text, false);
end $$;
select is(pg_temp.offered(current_setting('t.o11')::uuid), 'Supplier B 1 piece 1000 EUR 1, Supplier A 1 piece 1000 EUR -7, Supplier C 1 piece 1000 EUR -7',
  'the preferred article first, then by the day of arrival and the name, against the day the line is wanted');

-- cartons of 6, at least 4 of them and always two at a time
do $$ begin
  insert into public.item_units (workspace_id, item_id, unit, factor_num, factor_den) values (pg_temp.u(101), pg_temp.u(412), 'carton', 6, 1);
  perform pg_temp.article(6, 1, 12, 1500, 2, p_unit => 'carton');
  perform pg_temp.article(7, 2, 12, 1500, 3, p_min => 4, p_multiple => 2, p_unit => 'carton');
  perform pg_temp.article(8, 3, 12, 300, 4, p_multiple => 5);
  perform set_config('t.o12', pg_temp.order_of(jsonb_build_array(pg_temp.line(12, '8')), true)::text, false);
end $$;
select is(pg_temp.offered(current_setting('t.o12')::uuid),
  'Supplier A 2 carton 3000 EUR -, Supplier B 4 carton 6000 EUR -, Supplier C 10 piece 3000 EUR -',
  'whole purchase units, then at least the minimum and up to the next multiple');

-- no price, no lead time, the lead time of the supplier, another currency
do $$ begin
  perform pg_temp.article(10, 1, 13, null, null);
  perform pg_temp.article(11, 2, 13, 900, 1, p_currency => 'USD');
  perform pg_temp.article(12, 3, 13, 800, null);
  perform set_config('t.o13', pg_temp.order_of(jsonb_build_array(pg_temp.line(13, '2')), true, pg_temp.today() + 4)::text, false);
end $$;
select is(pg_temp.offered(current_setting('t.o13')::uuid), 'Supplier B 2 piece 1800 USD -3, Supplier C 2 piece 1600 EUR 5, Supplier A 2 piece - - -',
  'another currency as it is; the lead time of the supplier where the article has none; no price and no day stay unknown, last');
select is((pg_temp.offers(current_setting('t.o13')::uuid) -> 2 -> 'arrives_on')::text || (pg_temp.offers(current_setting('t.o13')::uuid) -> 2 -> 'unit_price_cents')::text,
  'nullnull', 'unknown is told as null, not left out');

-- articles that are not offered
do $$ begin
  update public.supplier_item_mappings set active = false where id = pg_temp.u(611);
  update public.suppliers set status = 'archived' where id = pg_temp.u(303);
end $$;
select is(pg_temp.offered(current_setting('t.o13')::uuid), 'Supplier A 2 piece - - -', 'neither an article put away nor one of an inactive supplier is offered');
do $$ begin
  update public.suppliers set status = 'active' where id = pg_temp.u(303);
  perform set_config('t.o14', pg_temp.order_of(jsonb_build_array(pg_temp.line(14, '2')), true)::text, false);
  perform pg_temp.have(15, '20');
  perform pg_temp.article(13, 1, 15, 900, 1);
  perform set_config('t.o15', pg_temp.order_of(jsonb_build_array(pg_temp.line(15, '12')), true)::text, false);
end $$;
select is(pg_temp.offers(current_setting('t.o14')::uuid), '[]'::jsonb, 'an item nobody sells has no offer');
select is(pg_temp.says(current_setting('t.o15')::uuid), '12 = 12 + 0 + 0', 'enough on hand: nothing is needed');
select ok(not (pg_temp.supply(1, current_setting('t.o15')::uuid)::jsonb #> '{lines,0}') ? 'offers', 'and nothing is offered');

-- ── who may ask ──
select is(pg_temp.says(current_setting('t.o10')::uuid, 2), '12 = 4 + 0 + 8', 'a seller who sees the stock gets the figures');
select ok(pg_temp.supply(2, current_setting('t.o10')::uuid) not like '%offers%', 'and no offers without the right to buy');
select ok(pg_temp.supply(2, current_setting('t.o10')::uuid) not like '%cents%', 'and no price');
select is(pg_temp.supply(4, current_setting('t.o10')::uuid), 'ERR DKN01', 'whoever reads orders but neither stock nor purchases is refused');
select alike(pg_temp.run_as(4, format('select public.customer_order_v1(%L, %L)::text', pg_temp.u(101), current_setting('t.o10'))), '{%', 'though they read the order itself');
select is(pg_temp.supply(5, current_setting('t.o10')::uuid), 'ERR DKN01', 'someone of another business is refused');
select is(pg_temp.supply(5, current_setting('t.o10')::uuid, 102), 'ERR DKN01', 'and gets no order of this one by naming their own business');
select is(pg_temp.supply(1, pg_temp.u(999)), 'ERR DKN01', 'an order that does not exist is refused the same way');
select ok(not has_function_privilege('anon', 'public.order_supply_v1(uuid, uuid)', 'execute'), 'nobody asks without signing in');

-- ── orders that need nothing said ──
do $$ begin
  perform set_config('t.o16', pg_temp.order_of(jsonb_build_array(pg_temp.line(16, '2')), true)::text, false);
  perform set_config('t.cancelled', pg_temp.run_as(1, format('select public.cancel_customer_order_v1(%L, %L, %L)::text', pg_temp.u(101), current_setting('t.o16'), 'a change of mind')), false);
  perform set_config('t.o17', pg_temp.order_of(jsonb_build_array(jsonb_build_object('description', 'Advice', 'quantity', '1', 'unit_price', '10',
    'basis', 'net', 'supply', 'general', 'base_quantity', '1')), false)::text, false);
end $$;
select is((select status from public.customer_orders where id = current_setting('t.o16')::uuid) || ' ' || pg_temp.supply(1, current_setting('t.o16')::uuid),
  'cancelled null', 'a cancelled order needs nothing');
select is(pg_temp.supply(1, current_setting('t.o17')::uuid), 'null', 'an order without goods answers nothing');
-- a return of what was delivered, then what is left of the order is closed
do $$ begin
  perform set_config('t.return', pg_temp.run_as(1, format($s$select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, '', 'Back', %L::jsonb, %L::jsonb)::text$s$,
    pg_temp.u(101), pg_temp.u(203), jsonb_build_array(pg_temp.line(6, '1') || jsonb_build_object('line_id',
      (select r.lines #>> '{0,line_id}' from public.customer_order_revisions r where r.order_id = current_setting('t.o6')::uuid and r.status = 'confirmed'))),
    jsonb_build_object('order_type', 'return', 'returns_order_id', current_setting('t.o6')))), false);
  perform pg_temp.run_as(1, format('select public.close_customer_order_rest_v1(%L, %L, 1, %L, %L)::text', pg_temp.u(101), current_setting('t.o6'), 'the rest is not wanted', pg_temp.u(952)));
end $$;
select is((select order_type from public.customer_orders where id = (current_setting('t.return')::jsonb ->> 'order_id')::uuid) || ' '
  || pg_temp.supply(1, (current_setting('t.return')::jsonb ->> 'order_id')::uuid), 'return null', 'goods that come back are not needed');
select is((select closed_at is not null from public.customer_orders where id = current_setting('t.o6')::uuid)::text || ' ' || pg_temp.supply(1, current_setting('t.o6')::uuid),
  'true null', 'an order whose rest was closed needs nothing');
do $$ begin update public.workspaces set feature_flags = feature_flags || '{"stockManagement": false}' where id = pg_temp.u(101); end $$;
select is(pg_temp.supply(1, current_setting('t.o10')::uuid), 'null', 'without stock management nothing is said');
do $$ begin update public.workspaces set feature_flags = feature_flags || '{"stockManagement": true}' where id = pg_temp.u(101); end $$;

-- ── the purchase draft from the offer that was chosen ──
create function pg_temp.draft(p_request int, p_supplier int, p_line jsonb) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.create_replenishment_draft_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_request),
    pg_temp.u(300 + p_supplier), jsonb_build_array(p_line)))
$$;
create function pg_temp.want(p_item int, p_quantity text, p_mapping int) returns jsonb language sql as $$
  select jsonb_build_object('item_id', pg_temp.u(400 + p_item), 'variant_id', null, 'quantity', p_quantity)
         || case when p_mapping is null then '{}'::jsonb else jsonb_build_object('mapping_id', pg_temp.u(600 + p_mapping)) end
$$;
do $$ begin
  perform set_config('t.before', (select count(*)::text from public.purchase_orders), false);
  perform set_config('t.b1', pg_temp.draft(960, 2, pg_temp.want(10, '8', 2)), false);
  perform set_config('t.b2', pg_temp.draft(960, 2, pg_temp.want(10, '8', 2)), false);
end $$;
select is((select string_agg(format('%s %s %s', trim_scale(l.quantity), l.unit_price_cents, o.supplier_id = pg_temp.u(302)), ',')
             from public.purchase_orders o join public.purchase_order_lines l on l.order_id = o.id
            where o.id = (current_setting('t.b1')::jsonb ->> 'id')::uuid), '8 2300 t', 'the draft buys the article that was named, which is not the preferred one');
select is((select count(*)::text from public.purchase_orders), ((current_setting('t.before'))::int + 1)::text, 'made twice with one request it is one order');
select is(pg_temp.says(current_setting('t.o10')::uuid), '12 = 4 + 0 + 8', 'a draft brings nothing yet, so the order still needs 8');
select is(pg_temp.drafted(current_setting('t.o10')::uuid), '8 ' || (current_setting('t.b1')::jsonb ->> 'id'), 'but all 8 stand in that draft, which the answer names');
select ok(not (pg_temp.supply(1, current_setting('t.o10')::uuid)::jsonb #> '{lines,0}') ? 'offers', 'so nothing is offered a second time');
select is(pg_temp.drafted(current_setting('t.o10')::uuid, 2), pg_temp.drafted(current_setting('t.o10')::uuid), 'a seller reads it too');
select is(pg_temp.draft(961, 2, pg_temp.want(10, '8', null)), 'ERR DKG11 {"field": "lines[0]", "reason": "mapping_unknown"}', 'without a named article only the preferred one counts, as before');
select alike(pg_temp.draft(962, 1, pg_temp.want(10, '8', null)), '{%', 'and it is found, as before');
select is(pg_temp.drafted(current_setting('t.o10')::uuid), '8 none', 'two drafts: never more than is needed, and none of them is named');
select is(pg_temp.draft(963, 1, pg_temp.want(10, '8', 2)), 'ERR DKG11 {"field": "lines[0]", "reason": "mapping_unknown"}', 'an article of another supplier is refused');
select is(pg_temp.draft(964, 1, pg_temp.want(10, '8', 3)), 'ERR DKG11 {"field": "lines[0]", "reason": "mapping_unknown"}', 'and one of another item');
select is(pg_temp.draft(965, 2, pg_temp.want(13, '2', 11)), 'ERR DKG11 {"field": "lines[0]", "reason": "mapping_unknown"}', 'and one put away');

-- a draft that holds a part, one that two lines share, and one of an order that is sent
do $$ begin
  perform pg_temp.article(20, 1, 17, 1000, 1, p_preferred => true);
  perform set_config('t.part', pg_temp.order_of(jsonb_build_array(pg_temp.line(17, '8')), false)::text, false);
  perform set_config('t.p17', pg_temp.coming(17, 3, null, 'draft')::text, false);
  perform pg_temp.article(21, 1, 16, 1000, 1, p_preferred => true);
  perform set_config('t.share', pg_temp.order_of(jsonb_build_array(pg_temp.line(16, '4'), pg_temp.line(16, '8')), true)::text, false);
  perform set_config('t.p16', pg_temp.coming(16, 6, null, 'draft')::text, false);
end $$;
select is(pg_temp.drafted(current_setting('t.part')::uuid), '3 ' || current_setting('t.p17'), 'a draft of 3 holds 3 of the 8, for a draft order too');
select is(pg_temp.offered(current_setting('t.part')::uuid), 'Supplier A 5 piece 5000 EUR -', 'and the offers are for the other 5');
select is(pg_temp.drafted(current_setting('t.share')::uuid), '4, 2 ' || current_setting('t.p16'), 'two lines of one item share the draft, in their order');
select is((select string_agg(coalesce(l #>> '{offers,0,quantity}', '-'), ', ' order by i)
             from jsonb_array_elements(pg_temp.supply(1, current_setting('t.share')::uuid)::jsonb -> 'lines') with ordinality x (l, i)), '-, 6', 'and only the second still has an offer');
do $$ begin
  update public.purchase_orders set state = 'sent', sent_at = now(), sent_via = 'print' where id = current_setting('t.p17')::uuid;
end $$;
select is(pg_temp.says(current_setting('t.part')::uuid) || ' / ' || pg_temp.drafted(current_setting('t.part')::uuid), '8 = 0 + 3 + 5 / 0 none',
  'once it is sent the goods are on their way and stand in no draft');

-- an article of one variant: offered to a line that names it or names none, never to a line of another one
do $$ begin
  insert into public.item_variants (id, workspace_id, item_id, canonical) values
    (pg_temp.u(501), pg_temp.u(101), pg_temp.u(418), 'size:xl'), (pg_temp.u(502), pg_temp.u(101), pg_temp.u(418), 'size:m');
  perform pg_temp.article(14, 1, 18, 900, 1);
  perform pg_temp.article(15, 2, 18, 900, 2);
  update public.supplier_item_mappings set variant_id = pg_temp.u(501) where id = pg_temp.u(615);
  perform set_config('t.o18', pg_temp.order_of(jsonb_build_array(pg_temp.line(18, '1') || jsonb_build_object('variant_id', pg_temp.u(501)),
    pg_temp.line(18, '1') || jsonb_build_object('variant_id', pg_temp.u(502)), pg_temp.line(18, '1')), false)::text, false);
end $$;
select is((select string_agg((select string_agg(o ->> 'article_ref', '+' order by j) from jsonb_array_elements(l -> 'offers') with ordinality y (o, j)), ', ' order by i)
             from jsonb_array_elements(pg_temp.supply(1, current_setting('t.o18')::uuid)::jsonb -> 'lines') with ordinality x (l, i)),
  'ART-14+ART-15, ART-14, ART-14+ART-15', 'an article of one variant is not offered for another');
select is(pg_temp.draft(966, 2, pg_temp.want(18, '1', 15) || jsonb_build_object('variant_id', pg_temp.u(502))),
  'ERR DKG11 {"field": "lines[0]", "reason": "mapping_unknown"}', 'nor bought for it');

select * from finish();
rollback;
