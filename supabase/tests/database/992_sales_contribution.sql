-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What a quote or an order is estimated to earn (sales_contribution_v1): the net sale less what the goods cost. Twelve
-- mugs at 45.00 with four on hand at 22.00 and eight to buy at 25.00 leave 252.00, which is 46.7 % of the net sale, and
-- the figures stay when the four are delivered. A cost nobody recorded, one in another currency and a unit nobody can
-- convert are named and never taken as zero. Whoever may not see costs is refused, and neither the quote nor the order
-- carries any of it. Nothing is written by asking. Rolled back.
begin;
select plan(44);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00054062' || lpad(n::text, 4, '0'))::uuid;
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
       'contribution' || n || '@example.test', '', now(), now(), now() from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
select pg_temp.u(w), 'Contribution ' || w, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(o),
       '{"moneyTab": true, "invoicing": true, "standaloneInvoicing": true, "customerQuotes": true, "services": true,
         "stockManagement": true, "stockTakeOut": true, "stockReorder": true, "goodsDelivery": true, "billingCustomers": true,
         "salesOrders": true, "purchases": true, "purchaseOrders": true, "supplyExpenses": true,
         "supplierContacts": true}'::jsonb,
       '{"admin": ["managePurchases"], "member": ["issueInvoices", "viewStock", "manageStock"]}'::jsonb,
       'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
       '4 avenue de Castelnau, 34120 Pézenas'
  from (values (101, 1), (102, 5)) x (w, o);
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now() where id in (pg_temp.u(101), pg_temp.u(102));
-- 1 owns the business, 2 sells and sees the stock, 3 is the customer, 4 buys and reads no quote and no order, 5 owns another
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
select pg_temp.u(400 + n), pg_temp.u(101), 'Item ' || n, 1000, true, 'piece', 'none', true from generate_series(1, 30) n;
insert into public.workspace_units (workspace_id, code, label, dimension, factor_num, factor_den)
values (pg_temp.u(101), 'carton', 'Carton', 'count', 1, 1);
insert into public.suppliers (id, workspace_id, supplier_number, name, order_lead_days) values
  (pg_temp.u(301), pg_temp.u(101), 'S-1', 'Supplier A', null),
  (pg_temp.u(302), pg_temp.u(101), 'S-2', 'Supplier B', null),
  (pg_temp.u(303), pg_temp.u(101), 'S-3', 'Supplier C', 9);


-- puts goods of item n on hand as one lot; without a cost nobody recorded what it cost
create function pg_temp.have(n int, p_quantity text, p_cost bigint default null, p_variant uuid default null) returns void language plpgsql as $f$
declare v text;
begin
  v := pg_temp.run_as(1, format('select public.stock_move_v1(%L, %L, %L::jsonb, %L)::text', pg_temp.u(101), gen_random_uuid(),
    jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('item_id', pg_temp.u(400 + n), 'variant_id', p_variant, 'quantity', p_quantity,
      'new_lot', jsonb_build_object('total_cost_minor', coalesce(p_cost, 0)), 'from', pg_temp.place('supplier'),
      'to', (select id from public.stock_locations where workspace_id = pg_temp.u(101) and code = 'MAIN')))), 'receipt'));
  if v like 'ERR %' then raise exception 'fixture stock: %', v; end if;
  if p_cost is null then
    update public.stock_lots set cost_state = 'unknown', total_cost_minor = 0
     where id = (v::jsonb #>> '{movements,0,lot_id}')::uuid;
    if not found then raise exception 'fixture lot: %', v; end if;
  end if;
end $f$;
-- the preferred article of item n
create function pg_temp.article(n int, p_item int, p_price bigint, p_currency text default 'EUR', p_unit text default null, p_variant uuid default null)
returns void language sql as $$
  insert into public.supplier_item_mappings (id, workspace_id, supplier_id, item_id, variant_id, article_ref, purchase_unit, active, preferred,
    net_price_cents, price_currency, min_order_quantity, order_multiple)
  values (pg_temp.u(600 + n), pg_temp.u(101), pg_temp.u(301), pg_temp.u(400 + p_item), p_variant, 'ART-' || n, p_unit, true, true,
    p_price, case when p_price is not null then p_currency end, case when p_unit is null then 50 end, case when p_unit is null then 50 end)
$$;
-- a goods line; without a quantity or a price it is not finished
create function pg_temp.line(n int, p_quantity text, p_price text default '45', p_basis text default 'net', p_unit text default 'piece')
returns jsonb language sql as $$
  select jsonb_strip_nulls(jsonb_build_object('description', 'Item ' || n, 'quantity', p_quantity, 'unit_price', p_price, 'basis', p_basis,
    'supply', 'goods', 'item_id', pg_temp.u(400 + n), 'base_quantity', '1',
    'unit', jsonb_build_object('code', p_unit, 'label', p_unit, 'un_ece_code', 'C62')))
$$;
create function pg_temp.service(p_price text) returns jsonb language sql as $$
  select jsonb_build_object('description', 'Engraving', 'quantity', '1', 'unit_price', p_price, 'basis', 'net', 'supply', 'general',
    'base_quantity', '1', 'unit', jsonb_build_object('code', 'piece', 'label', 'piece', 'un_ece_code', 'C62'))
$$;
-- an order of these lines, confirmed when asked; its id
create function pg_temp.order_of(p_lines jsonb, p_confirm boolean) returns uuid language plpgsql as $f$
declare v text; v_o uuid;
begin
  v := pg_temp.run_as(1, format($s$select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, '', 'Mugs', %L::jsonb)::text$s$,
    pg_temp.u(101), pg_temp.u(203), p_lines));
  if v like 'ERR %' then raise exception 'fixture order: %', v; end if;
  v_o := (v::jsonb ->> 'order_id')::uuid;
  if p_confirm then
    v := pg_temp.run_as(1, format('select public.confirm_customer_order_v1(%L, %L, 1, 1)::text', pg_temp.u(101), v_o));
    if v like 'ERR %' then raise exception 'fixture confirmation: %', v; end if;
  end if;
  return v_o;
end $f$;

-- a quote of these lines, sent when asked; its id
create function pg_temp.quote_of(p_lines jsonb, p_send boolean) returns uuid language plpgsql as $f$
declare v text; v_q uuid;
begin
  v := pg_temp.run_as(1, format($s$select public.save_customer_quote_draft_v1(%L, null, null, %L, %L, %L, '', '', 'Mugs', %L::jsonb)::text$s$,
    pg_temp.u(101), pg_temp.u(203), pg_temp.today(), pg_temp.today() + 30, p_lines));
  if v like 'ERR %' then raise exception 'fixture quote: %', v; end if;
  v_q := (v::jsonb ->> 'quote_id')::uuid;
  if p_send then
    v := pg_temp.run_as(1, format('select public.send_customer_quote_v1(%L, %L, 1, 1)::text', pg_temp.u(101), v_q));
    if v like 'ERR %' then raise exception 'fixture sending: %', v; end if;
  end if;
  return v_q;
end $f$;
-- p_quantity of the first line of an order leaves
create function pg_temp.deliver(p_order uuid, p_quantity text) returns void language plpgsql as $f$
declare v text;
begin
  v := pg_temp.run_as(1, format('select public.deliver_goods_v1(%L, %L, %L, %L::jsonb, %L)::text', pg_temp.u(101), 'order', p_order,
    jsonb_build_array(jsonb_build_object('line_id', (select r.lines #>> '{0,line_id}' from public.customer_order_revisions r
      where r.order_id = p_order and r.status = 'confirmed' and r.superseded_at is null), 'quantity', p_quantity)), gen_random_uuid()));
  if v like 'ERR %' then raise exception 'fixture delivery: %', v; end if;
end $f$;
-- the whole answer about a document, as user n asks it of business w
create function pg_temp.asks(n int, p_kind text, p_id uuid, w int default 101) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.sales_contribution_v1(%L, %L, %L)::text', pg_temp.u(w), p_kind, p_id))
$$;
-- the sums in words: net sale, known cost, contribution, percent
create function pg_temp.sums(p_kind text, p_id uuid) returns text language sql as $$
  select format('%s - %s = %s, %s %%', coalesce(a ->> 'net_cents', '?'), a ->> 'cost_cents', coalesce(a ->> 'contribution_cents', '?'), coalesce(a ->> 'percent', '?'))
    from (select pg_temp.asks(1, p_kind, p_id)::jsonb as a) x
$$;
-- each line in words: where its goods come from at which cost, and what has none and why
create function pg_temp.lines(p_kind text, p_id uuid) returns text language sql as $$
  select string_agg(concat_ws(' + ', (select string_agg(format('%s %s x %s = %s', p ->> 'quantity', p ->> 'from', p ->> 'unit_cost', p ->> 'cost_cents'), ' + ' order by j)
           from jsonb_array_elements(l -> 'parts') with ordinality y (p, j)), coalesce(l ->> 'without_cost', '?') || ' ' || (l ->> 'reason')), ', ' order by i)
    from jsonb_array_elements(pg_temp.asks(1, p_kind, p_id)::jsonb -> 'lines') with ordinality x (l, i)
$$;
create function pg_temp.kept(p_name text) returns uuid language sql stable as $$ select current_setting('t.' || p_name)::uuid $$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── twelve at 45.00, four on hand at 22.00, eight to buy at 25.00 ──
do $$ begin
  perform pg_temp.have(1, '4', 8800);
  perform pg_temp.article(1, 1, 2500);
  perform set_config('t.q', pg_temp.quote_of(jsonb_build_array(pg_temp.line(1, '12')), false)::text, false);
  perform set_config('t.sent', pg_temp.quote_of(jsonb_build_array(pg_temp.line(1, '12')), true)::text, false);
  perform set_config('t.draft', pg_temp.order_of(jsonb_build_array(pg_temp.line(1, '12')), false)::text, false);
end $$;
select is(pg_temp.sums('quote', pg_temp.kept('q')), '54000 - 28800 = 25200, 46.7 %', 'a draft quote earns 252.00, 46.7 % of the net sale');
select is(pg_temp.lines('quote', pg_temp.kept('q')), '4 stock x 2200 = 8800 + 8 supplier x 2500 = 20000', 'four from stock, eight from the supplier');
select is(pg_temp.sums('quote', pg_temp.kept('sent')), '54000 - 28800 = 25200, 46.7 %', 'the same once it is sent');
select is(pg_temp.sums('order', pg_temp.kept('draft')), '54000 - 28800 = 25200, 46.7 %', 'and as a draft order');
create temp table shown as select
  pg_temp.run_as(1, format('select public.customer_quote_v1(%L, %L)::text', pg_temp.u(101), pg_temp.kept('sent'))) as quote,
  pg_temp.run_as(1, format('select public.customer_order_v1(%L, %L)::text', pg_temp.u(101), pg_temp.kept('draft'))) as sales_order;
select is(pg_temp.asks(1, 'order', pg_temp.kept('draft'))::jsonb - 'lines',
  '{"currency": "EUR", "net_cents": 54000, "complete": true, "cost_cents": 28800, "contribution_cents": 25200, "percent": "46.7"}'::jsonb,
  'the whole answer above the lines');
select is((pg_temp.asks(1, 'order', pg_temp.kept('draft'))::jsonb #> '{lines,0}') - 'parts' - 'line_id',
  '{"description": "Item 1", "net_cents": 54000, "unit": "piece", "without_cost": "0", "reason": null}'::jsonb, 'and what a line says beside its parts');
select is(pg_temp.asks(1, 'order', pg_temp.kept('draft'))::jsonb #>> '{lines,0,line_id}',
  (select r.lines #>> '{0,line_id}' from public.customer_order_revisions r where r.order_id = pg_temp.kept('draft')), 'the line is the line of the order');

-- the goods leave, the estimate stays
do $$ begin
  perform pg_temp.have(2, '4', 8800);
  perform pg_temp.article(2, 2, 2500);
  perform set_config('t.o', pg_temp.order_of(jsonb_build_array(pg_temp.line(2, '12')), true)::text, false);
end $$;
select is(pg_temp.lines('order', pg_temp.kept('o')) || ' / ' || pg_temp.sums('order', pg_temp.kept('o')),
  '4 stock x 2200 = 8800 + 8 supplier x 2500 = 20000 / 54000 - 28800 = 25200, 46.7 %', 'a confirmed order does not take its own promise for another one''s');
do $$ begin perform pg_temp.deliver(pg_temp.kept('o'), '4'); end $$;
select is(pg_temp.lines('order', pg_temp.kept('o')) || ' / ' || pg_temp.sums('order', pg_temp.kept('o')),
  '4 delivered x 2200 = 8800 + 8 supplier x 2500 = 20000 / 54000 - 28800 = 25200, 46.7 %', 'after the four are delivered the figures stay');
do $$ begin perform pg_temp.have(2, '8', 20000); perform pg_temp.deliver(pg_temp.kept('o'), '8'); end $$;
select is(pg_temp.lines('order', pg_temp.kept('o')) || ' / ' || pg_temp.sums('order', pg_temp.kept('o')),
  '12 delivered x 2400 = 28800 / 54000 - 28800 = 25200, 46.7 %', 'and all of them delivered, at the average of what left');

-- a quote that became an order says what its order says
do $$ declare v text; begin
  perform pg_temp.have(3, '4', 8800);
  perform pg_temp.article(3, 3, 2500);
  perform set_config('t.became', pg_temp.quote_of(jsonb_build_array(pg_temp.line(3, '12')), true)::text, false);
  v := pg_temp.run_as(1, format('select public.record_customer_quote_decision_v1(%L, %L, 1, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.kept('became'), 'accepted',
    pg_temp.today(), 'email', ''));
  if v like 'ERR %' then raise exception 'fixture decision: %', v; end if;
  v := pg_temp.run_as(1, format('select public.create_order_from_quote_v1(%L, %L)::text', pg_temp.u(101), pg_temp.kept('became')));
  if v like 'ERR %' then raise exception 'fixture conversion: %', v; end if;
  v := pg_temp.run_as(1, format('select public.confirm_customer_order_v1(%L, %L, 1, 1)::text', pg_temp.u(101), v::jsonb ->> 'order_id'));
  if v like 'ERR %' then raise exception 'fixture confirmation: %', v; end if;
end $$;
select is(pg_temp.lines('quote', pg_temp.kept('became')), '4 stock x 2200 = 8800 + 8 supplier x 2500 = 20000', 'the promise of its own order does not take the goods away from the quote');
do $$ begin perform pg_temp.deliver((select o.id from public.customer_orders o where o.origin_quote_id = pg_temp.kept('became')), '4'); end $$;
select is(pg_temp.lines('quote', pg_temp.kept('became')), '4 delivered x 2200 = 8800 + 8 supplier x 2500 = 20000', 'nor does the delivery of that order');

-- ── what has no cost is named ──
do $$ begin
  perform pg_temp.have(4, '3', 6600);
  perform pg_temp.have(4, '1');
  perform pg_temp.article(4, 4, 2500);
  perform set_config('t.lot', pg_temp.order_of(jsonb_build_array(pg_temp.line(4, '12')), true)::text, false);
  perform pg_temp.have(5, '2', 4400);
  perform set_config('t.none', pg_temp.order_of(jsonb_build_array(pg_temp.line(5, '5')), false)::text, false);
  perform pg_temp.article(6, 6, null);
  perform set_config('t.unpriced', pg_temp.order_of(jsonb_build_array(pg_temp.line(6, '5')), false)::text, false);
  perform set_config('t.service', pg_temp.quote_of(jsonb_build_array(pg_temp.line(1, '12'), pg_temp.service('60')), true)::text, false);
end $$;
select is(pg_temp.lines('order', pg_temp.kept('lot')) || ' / ' || pg_temp.sums('order', pg_temp.kept('lot')),
  '3 stock x 2200 = 6600 + 8 supplier x 2500 = 20000 + 1 none / 54000 - 26600 = ?, ? %', 'one of the four without a known cost: neither a contribution nor a percentage');
select is(pg_temp.asks(1, 'order', pg_temp.kept('lot'))::jsonb -> 'complete', 'false'::jsonb, 'and it says that it is not complete');
do $$ begin perform pg_temp.deliver(pg_temp.kept('lot'), '4'); end $$;
select is(pg_temp.lines('order', pg_temp.kept('lot')), '3 delivered x 2200 = 6600 + 8 supplier x 2500 = 20000 + 1 none', 'nor does it cost anything once it is delivered');
select is(pg_temp.lines('order', pg_temp.kept('none')), '2 stock x 2200 = 4400 + 3 none', 'without a preferred article the rest has no cost');
select is(pg_temp.lines('order', pg_temp.kept('unpriced')), '5 none', 'an article without a price is none');
select is(pg_temp.lines('quote', pg_temp.kept('service')) || ' / ' || pg_temp.sums('quote', pg_temp.kept('service')),
  '4 stock x 2200 = 8800 + 8 supplier x 2500 = 20000, ? none / 60000 - 28800 = ?, ? %', 'a service beside the goods has no cost recorded');

-- ── currencies, VAT, units ──
do $$ begin
  perform pg_temp.have(7, '4', 8800);
  perform pg_temp.article(7, 7, 2500, 'USD');
  perform set_config('t.usd', pg_temp.quote_of(jsonb_build_array(pg_temp.line(7, '12')), true)::text, false);
  perform set_config('t.gross', pg_temp.quote_of(jsonb_build_array(pg_temp.line(1, '12', '54', 'gross')), false)::text, false);
  perform set_config('t.gross_sent', pg_temp.quote_of(jsonb_build_array(pg_temp.line(1, '12', '54', 'gross')), true)::text, false);
  insert into public.item_units (workspace_id, item_id, unit, factor_num, factor_den) values (pg_temp.u(101), pg_temp.u(408), 'carton', 6, 1);
  perform pg_temp.article(8, 8, 15000, p_unit => 'carton');
  perform set_config('t.carton', pg_temp.quote_of(jsonb_build_array(pg_temp.line(8, '8'), pg_temp.line(8, '2', '270', p_unit => 'carton')), false)::text, false);
  perform set_config('t.crate', pg_temp.quote_of(jsonb_build_array(pg_temp.line(8, '1', p_unit => 'crate')), false)::text, false);
end $$;
select is(pg_temp.lines('quote', pg_temp.kept('usd')) || ' / ' || pg_temp.sums('quote', pg_temp.kept('usd')),
  '4 stock x 2200 = 8800 + 8 currency / 54000 - 8800 = ?, ? %', 'an article in another currency is not compared and not converted');
select is(pg_temp.sums('quote', pg_temp.kept('gross')), '54000 - 28800 = 25200, 46.7 %', '12 at 54.00 with 20 % VAT in it are the same');
select is(pg_temp.sums('quote', pg_temp.kept('gross_sent')), '54000 - 28800 = 25200, 46.7 %', 'and so they are once the quote is sent');
select is(pg_temp.lines('quote', pg_temp.kept('carton')) || ' / ' || pg_temp.sums('quote', pg_temp.kept('carton')),
  '8 supplier x 2500 = 20000, 12 supplier x 2500 = 30000 / 90000 - 50000 = 40000, 44.4 %', 'a carton of 6 at 150.00 is 25.00 a piece, bought or sold');
select is(pg_temp.lines('quote', pg_temp.kept('crate')), '? unit', 'a unit nobody can convert is named');

-- ── a draft that is not finished ──
do $$ begin
  perform set_config('t.open', pg_temp.quote_of(jsonb_build_array(pg_temp.line(1, '12'), pg_temp.line(8, '1', null)), false)::text, false);
  perform set_config('t.blank', pg_temp.order_of(jsonb_build_array(pg_temp.line(1, null)), false)::text, false);
  perform set_config('t.free', pg_temp.order_of(jsonb_build_array(pg_temp.line(1, '1', '0')), false)::text, false);
end $$;
select is(pg_temp.lines('quote', pg_temp.kept('open')) || ' / ' || pg_temp.sums('quote', pg_temp.kept('open')),
  '4 stock x 2200 = 8800 + 8 supplier x 2500 = 20000, 1 supplier x 2500 = 2500 + 0 open / ? - 31300 = ?, ? %', 'a line without a price is open, and there is no net sale');
select is(pg_temp.lines('order', pg_temp.kept('blank')), '? open', 'and so is one without a quantity');
select is(pg_temp.sums('order', pg_temp.kept('free')), '0 - 2200 = -2200, ? %', 'a net sale of nothing has a contribution and no percentage');

-- ── what counts of an order ──
do $$ declare v text; begin
  perform pg_temp.have(13, '4', 8800);
  perform pg_temp.article(14, 13, 2500);
  perform set_config('t.amended', pg_temp.order_of(jsonb_build_array(pg_temp.line(13, '12')), true)::text, false);
  v := pg_temp.run_as(1, format('select public.amend_customer_order_v1(%L, %L)::text', pg_temp.u(101), pg_temp.kept('amended')));
  if v like 'ERR %' then raise exception 'fixture amendment: %', v; end if;
  update public.customer_order_revisions set lines = jsonb_set(lines, '{0,quantity}', '"1"')
   where order_id = pg_temp.kept('amended') and status = 'draft';
  -- with deliveries off the invoice takes the goods from the stock by itself
  update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": false}'::jsonb where id = pg_temp.u(101);
  perform pg_temp.have(14, '12', 24000);
  perform set_config('t.invoiced', pg_temp.order_of(jsonb_build_array(pg_temp.line(14, '12')), true)::text, false);
  v := pg_temp.run_as(1, format('select public.prepare_order_invoice_v1(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.kept('invoiced'), pg_temp.today(), pg_temp.today() + 30));
  if v like 'ERR %' then raise exception 'fixture invoice draft: %', v; end if;
  v := pg_temp.run_as(1, format('select public.invoice_customer_order_v1(%L, %L, %s, %L)::text', pg_temp.u(101), pg_temp.kept('invoiced'), v::jsonb ->> 'draft_revision', gen_random_uuid()));
  if v like 'ERR %' then raise exception 'fixture invoice: %', v; end if;
  update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": true}'::jsonb where id = pg_temp.u(101);
end $$;
select is(pg_temp.sums('order', pg_temp.kept('amended')), '54000 - 28800 = 25200, 46.7 %', 'an open amendment does not count');
select is((select coalesce(sum(b.quantity), 0)::int from public.stock_balances b where b.item_id = pg_temp.u(414) and public.stock_real_site(b.location_id) is not null)
  || ' / ' || pg_temp.lines('order', pg_temp.kept('invoiced')), '0 / 12 delivered x 2000 = 24000', 'goods an invoice took by itself count at the cost of their lots');

-- ── what is there is shared ──
do $$ begin
  perform pg_temp.have(9, '4', 8800);
  perform pg_temp.article(9, 9, 2500);
  perform set_config('t.two', pg_temp.quote_of(jsonb_build_array(pg_temp.line(9, '3'), pg_temp.line(9, '9')), false)::text, false);
  perform pg_temp.have(10, '4', 8800);
  perform pg_temp.article(10, 10, 2500);
  perform pg_temp.order_of(jsonb_build_array(pg_temp.line(10, '3')), true);
  perform set_config('t.other', pg_temp.quote_of(jsonb_build_array(pg_temp.line(10, '12')), false)::text, false);
  perform pg_temp.have(11, '2', 4000);
  perform pg_temp.have(11, '1', 2600);
  perform set_config('t.mean', pg_temp.quote_of(jsonb_build_array(pg_temp.line(11, '1'), pg_temp.line(11, '2')), false)::text, false);
end $$;
select is(pg_temp.lines('quote', pg_temp.kept('two')), '3 stock x 2200 = 6600, 1 stock x 2200 = 2200 + 8 supplier x 2500 = 20000', 'two lines of one item share the four, in their order');
select is(pg_temp.lines('quote', pg_temp.kept('other')), '1 stock x 2200 = 2200 + 11 supplier x 2500 = 27500', 'what another order was promised is not there');
select is(pg_temp.lines('quote', pg_temp.kept('mean')), '1 stock x 2200 = 2200, 2 stock x 2200 = 4400', 'two lots on hand cost their average, by what is left of each');
do $$ begin
  insert into public.item_variants (id, workspace_id, item_id, canonical) values
    (pg_temp.u(501), pg_temp.u(101), pg_temp.u(412), 'size:xl'), (pg_temp.u(502), pg_temp.u(101), pg_temp.u(412), 'size:m');
  perform pg_temp.have(12, '2', 2000, pg_temp.u(501));
  perform pg_temp.have(12, '2', 6000, pg_temp.u(502));
  perform pg_temp.article(12, 12, 4000);
  perform pg_temp.article(13, 12, 5000, p_variant => pg_temp.u(501));
  perform set_config('t.variant', pg_temp.quote_of(jsonb_build_array(pg_temp.line(12, '2') || jsonb_build_object('variant_id', pg_temp.u(501)),
    pg_temp.line(12, '2') || jsonb_build_object('variant_id', pg_temp.u(502)), pg_temp.line(12, '1') || jsonb_build_object('variant_id', pg_temp.u(501)),
    pg_temp.line(12, '1') || jsonb_build_object('variant_id', pg_temp.u(502))), false)::text, false);
end $$;
select is(pg_temp.lines('quote', pg_temp.kept('variant')),
  '2 stock x 1000 = 2000, 2 stock x 3000 = 6000, 1 supplier x 5000 = 5000, 1 supplier x 4000 = 4000', 'a variant costs what its own lots and its own article cost');

-- ── who is answered ──
select is(pg_temp.asks(2, 'quote', pg_temp.kept('sent')) || ' ' || pg_temp.asks(2, 'order', pg_temp.kept('o')), 'ERR DKN01 ERR DKN01',
  'a seller who may not see costs is refused');
select is(pg_temp.asks(4, 'quote', pg_temp.kept('sent')) || ' ' || pg_temp.asks(4, 'order', pg_temp.kept('o')), 'ERR DKN01 ERR DKN01',
  'a buyer who may not read quotes and orders is refused');
select is(pg_temp.asks(5, 'quote', pg_temp.kept('sent')) || ' ' || pg_temp.asks(5, 'quote', pg_temp.kept('sent'), 102), 'ERR DKN01 ERR DKN01',
  'another business is refused, there and in its own');
select is(pg_temp.asks(5, 'order', pg_temp.kept('o')) || ' ' || pg_temp.asks(5, 'order', pg_temp.kept('o'), 102), 'ERR DKN01 ERR DKN01', 'for an order as well');
select is(pg_temp.asks(1, 'invoice', pg_temp.kept('o')) || ' ' || pg_temp.asks(1, null, pg_temp.kept('o')) || ' ' || pg_temp.asks(1, 'quote', pg_temp.kept('o')),
  'ERR DKN01 ERR DKN01 ERR DKN01', 'another kind of document is refused, and an order is no quote');
select ok(not has_function_privilege('anon', 'public.sales_contribution_v1(uuid, text, uuid)', 'execute'), 'nobody asks it without signing in');

-- ── when there is nothing to say ──
do $$ begin
  perform set_config('t.services', pg_temp.quote_of(jsonb_build_array(pg_temp.service('60')), true)::text, false);
  perform set_config('t.gone', pg_temp.order_of(jsonb_build_array(pg_temp.line(1, '1')), true)::text, false);
  perform pg_temp.run_as(1, format('select public.cancel_customer_order_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.kept('gone'), 'No longer wanted'));
end $$;
select is(pg_temp.asks(1, 'quote', pg_temp.kept('services')), 'null', 'a quote without goods has no estimate');
select is((select status from public.customer_orders where id = pg_temp.kept('gone')) || ' ' || pg_temp.asks(1, 'order', pg_temp.kept('gone')), 'cancelled null', 'a cancelled order has none');

-- ── the documents carry nothing of it ──
select is(pg_temp.run_as(1, format('select public.customer_quote_v1(%L, %L)::text', pg_temp.u(101), pg_temp.kept('sent'))), (select quote from shown), 'the quote is what it was');
select is(pg_temp.run_as(1, format('select public.customer_order_v1(%L, %L)::text', pg_temp.u(101), pg_temp.kept('draft'))), (select sales_order from shown), 'the order is what it was');
select ok((select s.quote like '{%' and s.sales_order like '{%' and (s.quote || s.sales_order) !~ '"(contribution_cents|cost_cents|unit_cost|without_cost|complete)"' from shown s),
  'and neither holds a cost or a contribution');
do $$ begin
  update public.workspaces set feature_flags = feature_flags || '{"stockManagement": false}'::jsonb where id = pg_temp.u(101);
end $$;
select is(pg_temp.asks(1, 'quote', pg_temp.kept('sent')), 'null', 'without stock management there is nothing to say');

select * from finish();
rollback;
