-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Goods put away at the price of their order cost that price and the VAT the business cannot deduct: 12 bags at 6.35 with 4.19 VAT are
-- 80.39. The bill of the order says how much, before or after the goods are put away, and gives it back when it is withdrawn; a cost
-- somebody typed, goods from before, a closed month and another business stay as they are. Rolled back.
begin;
select plan(41);

create function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8938-%s', lpad(n::text, 12, '0'))::uuid
$f$;
-- runs a call as the owner of business w; a refusal stops the file unless p_may_fail
create function pg_temp.does(w int, p_sql text, p_may_fail boolean default false) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(w - 100), 'role', 'authenticated')::text, true);
  set local role authenticated;
  begin execute p_sql into v; exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := format('ERR %s %s %s', sqlstate, sqlerrm, d);
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  if v like 'ERR %' and not p_may_fail then raise exception '% in %', v, p_sql; end if;
  return v;
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'cost-vat-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 5) n;
-- 101 is exempt and said so, 102 and 104 charge VAT, 103 is exempt by the default nobody confirmed
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, vat_id, feature_flags)
select pg_temp.u(w), 'Cost ' || w, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(w - 100), case when w in (102, 104) then 'vat_registered' else 'exempt' end,
       case when w in (102, 104) then 'FR40303265045' else '' end,
       '{"moneyTab": true, "services": true, "purchases": true, "purchaseOrders": true, "stockManagement": true, "stockReceiving": true, "stockTakeOut": true,
         "goodsDelivery": true, "salesOrders": true, "invoicing": true, "standaloneInvoicing": true, "billingCustomers": true}'
  from generate_series(101, 104) w;
update public.workspaces set vat_regime_confirmed_at = now() where id in (pg_temp.u(101), pg_temp.u(102), pg_temp.u(104));
update public.workspaces set vat_regime_confirmed_at = null where id = pg_temp.u(103);
update public.workspaces set street = '2 rue Y', city = 'Paris', postal_code = '75002', address = '2 rue Y, 75002 Paris', legal_id = '40303265000045' where id = pg_temp.u(104);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status)
select pg_temp.u(w + 100), pg_temp.u(w), pg_temp.u(w - 100), true, true, 'active' from generate_series(101, 104) w;
-- the rate the goods it sells are priced with
insert into public.vat_rates (workspace_id, label, percent, category, is_default, active, valid_from) values (pg_temp.u(104), '20 %', 20, 'S', true, true, '2000-01-01');
insert into public.suppliers (id, workspace_id, supplier_number, name)
select pg_temp.u(w + 300), pg_temp.u(w), 'S-1', 'Roaster' from generate_series(101, 104) w;
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable)
select pg_temp.u(w + 200), pg_temp.u(w), 'Coffee', 900, true, 'piece', 'none', true from generate_series(101, 104) w;

create temp table known (k text primary key, id uuid);
create function pg_temp.id(p_k text) returns uuid language sql stable as $f$ select id from known where k = p_k $f$;
-- business w orders pieces of coffee at a price, perhaps with a rate, and the order is sent
create function pg_temp.orders(p_k text, w int, p_pieces int, p_cents int, p_rate numeric default null) returns void language plpgsql as $f$
declare v uuid := gen_random_uuid();
begin
  insert into public.purchase_orders (id, workspace_id, year, number, supplier_id, state, currency, created_by_member_id)
  select v, pg_temp.u(w), 2026, count(*) + 1, pg_temp.u(w + 300), 'draft', 'EUR', pg_temp.u(w + 100) from public.purchase_orders where workspace_id = pg_temp.u(w);
  insert into public.purchase_order_lines (workspace_id, order_id, line_no, service_id, quantity, unit, unit_price_cents, vat_rate_percent)
  values (pg_temp.u(w), v, 1, pg_temp.u(w + 200), p_pieces, 'piece', p_cents, p_rate);
  update public.purchase_orders set state = 'sent', sent_at = now(), sent_via = 'print' where id = v;
  insert into known values (p_k, v);
end $f$;
-- pieces of an order arrive and are put away, at the price of the order unless a cost is said
create function pg_temp.arrives(p_k text, w int, p_pieces int, p_cost text default '{"state": "order_price"}') returns void language sql as $f$
  select pg_temp.does(w, format('select public.record_receipt_and_put_away_v1(%1$L, %2$L, %3$s, %8$L, %4$L::jsonb, %5$L, %6$L, %7$L::jsonb)::text',
    pg_temp.u(w), pg_temp.id(p_k), (select revision from public.purchase_orders where id = pg_temp.id(p_k)), jsonb_build_array(jsonb_build_object('line_no', 1, 'quantity', p_pieces)), '',
    gen_random_uuid(), jsonb_build_array(jsonb_build_object('line_no', 1, 'quantity', p_pieces::text, 'cost', p_cost::jsonb,
      'location_id', (select id from public.stock_locations where workspace_id = pg_temp.u(w) and code = 'MAIN'))), public.workspace_today(pg_temp.u(w))))
$f$;
-- a draft of the supplier's bill: amount before VAT, VAT, what of it can be deducted; the item is named unless p_item is false
create function pg_temp.drafts(p_k text, w int, p_net int, p_vat int, p_deducts int, p_item boolean default true, p_days_ago int default 0, p_of text default null, p_pieces int default 12) returns void language sql as $f$
  insert into known select p_k, (pg_temp.does(w, format('select public.save_purchase_draft_v1(%L, %L, 0, %L::jsonb)::text', pg_temp.u(w), gen_random_uuid(), jsonb_strip_nulls(jsonb_build_object(
    'kind', case when p_of is null then 'bill' else 'credit_note' end, 'original_document_id', pg_temp.id(p_of), 'supplier_id', pg_temp.u(w + 300), 'original_reference', p_k,
    'original_date', public.workspace_today(pg_temp.u(w)) - p_days_ago, 'payer_kind', 'unpaid', 'lines', jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('description', 'Coffee',
      'service_id', case when p_item then pg_temp.u(w + 200) end, 'quantity', p_pieces::text, 'unit', 'piece', 'net_cents', p_net, 'tax_cents', p_vat, 'gross_cents', p_net + p_vat, 'tax_rate_percent', round(p_vat * 100.0 / p_net, 2),
      'recoverable_tax_cents', p_deducts, 'recognition_kind', 'operating')))))))::jsonb ->> 'purchase_id')::uuid
$f$;
-- a draft is joined to an order, handed in and approved
create function pg_temp.approves(p_k text, w int, p_order text) returns void language plpgsql as $f$
begin
  perform pg_temp.does(w, format('select public.link_purchase_to_order_v1(%L, %L, %L)::text', pg_temp.u(w), pg_temp.id(p_k), pg_temp.id(p_order)));
  perform pg_temp.does(w, format('select public.submit_purchase_v1(%L, %L, 1, %L)::text', pg_temp.u(w), pg_temp.id(p_k), gen_random_uuid()));
  perform pg_temp.does(w, format('select public.decide_purchase_v1(%L, %L, 1, true, %L, %L)::text', pg_temp.u(w), pg_temp.id(p_k), '', gen_random_uuid()));
end $f$;
-- a bill of an order, approved at once
create function pg_temp.bills(p_order text, w int, p_net int, p_vat int, p_deducts int, p_item boolean default true, p_days_ago int default 0, p_pieces int default 12) returns void language plpgsql as $f$
begin
  perform pg_temp.drafts('bill ' || p_order, w, p_net, p_vat, p_deducts, p_item, p_days_ago, null, p_pieces);
  perform pg_temp.approves('bill ' || p_order, w, p_order);
end $f$;
-- what the lots of an order cost, the cheapest first
create function pg_temp.cost(p_k text) returns text language sql stable as $f$
  select string_agg(l.total_cost_minor::text, ' ' order by l.total_cost_minor) from public.stock_lots l
   where l.id in (select a.lot_id from public.stock_receipt_allocations a join public.purchase_order_lines o on o.id = a.order_line_id where o.order_id = pg_temp.id(p_k))
$f$;
-- makes the goods of an order arrive so many days earlier than today
create function pg_temp.earlier(p_k text, p_days int) returns void language plpgsql as $f$
begin
  set constraints all immediate;
  alter table public.stock_movements disable trigger user;
  update public.stock_movements m set occurred_at = m.occurred_at - make_interval(days => p_days) where m.lot_id in (select a.lot_id
    from public.stock_receipt_allocations a join public.purchase_order_lines o on o.id = a.order_line_id where o.order_id = pg_temp.id(p_k));
  alter table public.stock_movements enable trigger user;
  update public.stock_lot_vat_changes c set counts_from = c.counts_from - p_days where c.lot_id in (select a.lot_id
    from public.stock_receipt_allocations a join public.purchase_order_lines o on o.id = a.order_line_id where o.order_id = pg_temp.id(p_k));
end $f$;
-- the value of the goods of an order at the end of a day, by each of the two readers of a past day
create function pg_temp.worth(p_k text, w int, p_days_ago int) returns text language plpgsql as $f$
declare v_at timestamptz := (public.workspace_today(pg_temp.u(w)) - p_days_ago + 1)::timestamp at time zone 'Europe/Paris'; a jsonb; b jsonb; v text;
begin
  a := pg_temp.does(w, format('select public.stock_value_at_v1(%L, %L)::text', pg_temp.u(w), v_at))::jsonb -> 'items';
  b := pg_temp.does(w, format('select public.stock_valuation_v1(%L, %L)::text', pg_temp.u(w), v_at))::jsonb -> 'lines';
  select string_agg((x ->> 'value_minor') || '/' || (y ->> 'value_minor'), ' ') into v from jsonb_array_elements(a) x join jsonb_array_elements(b) y on y ->> 'lot_id' = x ->> 'lot_id'
   where (x ->> 'lot_id')::uuid in (select r.lot_id from public.stock_receipt_allocations r join public.purchase_order_lines o on o.id = r.order_line_id where o.order_id = pg_temp.id(p_k));
  return v;
end $f$;

-- ── the bill after the goods, and before them ──
do $$ begin perform pg_temp.orders('after', 101, 12, 635); perform pg_temp.arrives('after', 101, 12); end $$;
select is(pg_temp.cost('after'), '7620', 'while no bill is there and the order says no rate, the goods cost the price of the order');
do $$ begin perform pg_temp.orders('neighbour', 102, 12, 635); perform pg_temp.arrives('neighbour', 102, 12); perform pg_temp.bills('after', 101, 7620, 419, 0); end $$;
select is(pg_temp.cost('after'), '8039', 'the approved bill adds the VAT that cannot be deducted: 80.39');
select is(pg_temp.cost('neighbour'), '7620', 'the goods of another business stay as they are');
do $$ begin perform pg_temp.orders('before', 101, 12, 635); perform pg_temp.bills('before', 101, 7620, 419, 0); perform pg_temp.arrives('before', 101, 12); end $$;
select is(pg_temp.cost('before'), '8039', 'a bill approved before the goods are put away counts at once');
select is((select jsonb_path_query_first(pg_temp.does(101, format('select public.stock_goods_trace_v1(%L, %L)::text', pg_temp.u(101), a.movement_id))::jsonb, '$.**.vat_minor')::text
  from public.stock_receipt_allocations a join public.purchase_order_lines o on o.id = a.order_line_id where o.order_id = pg_temp.id('before')), '419', 'the page of the goods is told how much of it is VAT');

-- ── how much can be deducted ──
do $$ begin perform pg_temp.orders('half', 102, 12, 635); perform pg_temp.arrives('half', 102, 12); perform pg_temp.bills('half', 102, 7620, 419, 210); end $$;
select is(pg_temp.cost('half'), '7829', 'a business that deducts a half has the other half in the cost');
do $$ begin perform pg_temp.orders('all', 102, 12, 635, 5.5); perform pg_temp.arrives('all', 102, 12); end $$;
select is(pg_temp.cost('all'), '7620', 'a business that charges VAT does not take the rate of the order into the cost');
do $$ begin perform pg_temp.bills('all', 102, 7620, 419, 419); end $$;
select is(pg_temp.cost('all'), '7620', 'and one that deducts all its VAT keeps the cost before VAT');

-- ── the rate on the order ──
do $$ begin perform pg_temp.orders('rate', 101, 12, 635, 5.5); perform pg_temp.arrives('rate', 101, 12); end $$;
select is(pg_temp.cost('rate'), '8039', 'a business that deducts no VAT takes price and VAT where the order says the rate');
do $$ begin perform pg_temp.bills('rate', 101, 7620, 400, 0); end $$;
select is(pg_temp.cost('rate'), '8020', 'what the bill says replaces it and is not added to it');
do $$ begin perform pg_temp.orders('unsaid', 103, 12, 635, 5.5); perform pg_temp.arrives('unsaid', 103, 12); end $$;
select is(pg_temp.cost('unsaid'), '7620', 'a business that never said how it stands to VAT is not taken for one that deducts none');

-- a business that charges no VAT enters what it pays: 6.70 a bag, tax included
do $$ begin perform pg_temp.orders('paid', 101, 12, 670); perform pg_temp.arrives('paid', 101, 12); perform pg_temp.bills('paid', 101, 7620, 419, 0); end $$;
select is(pg_temp.cost('paid'), '8040', 'a price that has the VAT in it already does not get it a second time');
do $$ begin perform pg_temp.orders('other price', 101, 12, 635); perform pg_temp.arrives('other price', 101, 12); perform pg_temp.bills('other price', 101, 7200, 396, 0); end $$;
select is(pg_temp.cost('other price'), '7620', 'nor one of which the bill does not show that it was before VAT');
do $$ begin perform pg_temp.orders('charges', 102, 12, 700); perform pg_temp.arrives('charges', 102, 12); perform pg_temp.bills('charges', 102, 7620, 419, 0); end $$;
select is(pg_temp.cost('charges'), '8862', 'in a business that charges VAT the price is before VAT, whatever the bill charges');

-- ── several lots, a part, rounding ──
do $$ begin perform pg_temp.orders('part', 101, 12, 635); perform pg_temp.arrives('part', 101, 5); perform pg_temp.bills('part', 101, 7620, 419, 0); end $$;
select is(pg_temp.cost('part'), '3350', 'a part delivery takes its part of the VAT: 31.75 and 1.75');
do $$ begin perform pg_temp.arrives('part', 101, 7); end $$;
select is((select sum(x::int)::int from unnest(string_to_array(pg_temp.cost('part'), ' ')) x), 8039, 'with the rest put away the two lots carry the whole bill');
do $$ begin perform pg_temp.orders('thirds', 101, 3, 333); perform pg_temp.arrives('thirds', 101, 1); perform pg_temp.arrives('thirds', 101, 1); perform pg_temp.arrives('thirds', 101, 1);
  perform pg_temp.bills('thirds', 101, 999, 55, 0, true, 0, 3); end $$;
select is(pg_temp.cost('thirds'), '351 351 352', 'three lots of one bill share its 55 cents of VAT, and none is lost or made');
do $$ begin perform pg_temp.orders('two bills', 101, 12, 635); perform pg_temp.arrives('two bills', 101, 12); perform pg_temp.bills('two bills', 101, 3175, 175, 0, true, 0, 5);
  perform pg_temp.drafts('second bill', 101, 4445, 244, 0, true, 0, null, 7); perform pg_temp.approves('second bill', 101, 'two bills'); end $$;
select is(pg_temp.cost('two bills'), '8039', 'a second bill of the same goods adds nothing twice');

-- ── the approval undone ──
do $$ begin perform public.purchase_bill_withdraw(pg_temp.id('bill after'), pg_temp.id('bill before'), pg_temp.u(201), gen_random_uuid()); end $$;
select is(pg_temp.cost('after'), '7620', 'a bill that is withdrawn gives its VAT back');
select is((select sum(amount_minor)::int from public.stock_lot_vat_changes c where c.lot_id in (select a.lot_id from public.stock_receipt_allocations a
  join public.purchase_order_lines o on o.id = a.order_line_id where o.order_id = pg_temp.id('after'))), 0, 'and nothing of it is kept beside the cost');
do $$ begin perform pg_temp.drafts('second for after', 101, 7620, 419, 0); perform pg_temp.approves('second for after', 101, 'after'); end $$;
select is(pg_temp.cost('after'), '8039', 'the bill that takes its place adds it again, once');
do $$ begin perform pg_temp.drafts('part back', 101, 1905, 105, 0, true, 0, 'bill rate');
  perform pg_temp.does(101, format('select public.apply_supplier_credit_note_v1(%L, %L, 1, %L)::text', pg_temp.u(101), pg_temp.id('part back'), gen_random_uuid())); end $$;
select is(pg_temp.cost('rate'), '8020', 'a credit note for a part of the goods leaves the cost of a piece');
do $$ begin perform pg_temp.drafts('rest back', 101, 5715, 295, 0, true, 0, 'bill rate');
  perform pg_temp.does(101, format('select public.apply_supplier_credit_note_v1(%L, %L, 1, %L)::text', pg_temp.u(101), pg_temp.id('rest back'), gen_random_uuid())); end $$;
select is(pg_temp.cost('rate'), '8039', 'a bill that is credited in full says nothing more: the rate of the order holds again');

-- ── what is said later, and what is never said ──
do $$ begin perform pg_temp.orders('later', 101, 12, 635); perform pg_temp.drafts('bill later', 101, 7620, 419, 0); perform pg_temp.arrives('later', 101, 12); end $$;
select is(pg_temp.cost('later'), '7620', 'a draft that names no order changes nothing');
do $$ begin perform pg_temp.approves('bill later', 101, 'later'); end $$;
select is(pg_temp.cost('later'), '8039', 'joined to its order after the goods were put away, it counts with its approval');
do $$ begin perform pg_temp.orders('share', 101, 12, 635); perform pg_temp.arrives('share', 101, 12); perform pg_temp.bills('share', 101, 7620, 419, null); end $$;
select is(pg_temp.cost('share'), '7620', 'a bill that does not say what can be deducted is approved and leaves the cost');
do $$ begin perform pg_temp.does(101, format('select public.qualify_purchase_tax_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), gen_random_uuid(), pg_temp.id('bill share'),
  '[{"line_no": 1, "tax_rate_percent": 5.5, "tax_cents": 419, "recoverable_tax_cents": 100}]')); end $$;
select is(pg_temp.cost('share'), '7939', 'once it is said, the rest is in the cost');
do $$ begin perform pg_temp.does(101, format('select public.qualify_purchase_tax_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), gen_random_uuid(), pg_temp.id('bill share'),
  '[{"line_no": 1, "tax_rate_percent": 5.5, "tax_cents": 419, "recoverable_tax_cents": 0}]')); end $$;
select is(pg_temp.cost('share'), '8039', 'and said again it is replaced');
do $$ begin perform pg_temp.orders('no item', 101, 12, 635); perform pg_temp.arrives('no item', 101, 12); perform pg_temp.bills('no item', 101, 7620, 419, 0, false); end $$;
select is((select state from public.purchase_documents where id = pg_temp.id('bill no item')) || ' ' || pg_temp.cost('no item'), 'approved 7620', 'a line that names no item is approved and leaves the cost: nothing is guessed');

-- ── what is never changed ──
do $$ begin perform pg_temp.orders('typed', 101, 12, 635); perform pg_temp.arrives('typed', 101, 12, '{"state": "known", "total_cost_minor": "8100"}'); perform pg_temp.bills('typed', 101, 7620, 419, 0); end $$;
select is(pg_temp.cost('typed'), '8100', 'a cost somebody typed is never changed');
do $$ begin perform pg_temp.orders('unknown', 101, 12, 635); perform pg_temp.arrives('unknown', 101, 12, '{"state": "unknown"}'); perform pg_temp.bills('unknown', 101, 7620, 419, 0); end $$;
select is(pg_temp.cost('unknown'), '0', 'a cost nobody knows stays unknown');
-- goods from before the update are those without a row beside their lot
do $$ begin perform pg_temp.orders('old', 101, 12, 635); perform pg_temp.arrives('old', 101, 12); delete from public.stock_lot_vat_changes c where c.lot_id in (select a.lot_id
  from public.stock_receipt_allocations a join public.purchase_order_lines o on o.id = a.order_line_id where o.order_id = pg_temp.id('old')); perform pg_temp.bills('old', 101, 7620, 419, 0); end $$;
select is(pg_temp.cost('old'), '7620', 'nor are goods that were put away before the update');

-- ── the value of the stock on an earlier day ──
do $$ begin perform pg_temp.orders('past', 101, 12, 635); perform pg_temp.arrives('past', 101, 12); perform pg_temp.earlier('past', 10); perform pg_temp.bills('past', 101, 7620, 419, 0, true, 3); end $$;
select is(pg_temp.worth('past', 101, 4), '7620/7620', 'on the day before the bill the goods are worth what they were');
select is(pg_temp.worth('past', 101, 3), '8039/8039', 'from the day of the bill on the VAT is in the value');
do $$ begin
  perform pg_temp.orders('closed', 101, 12, 635); perform pg_temp.arrives('closed', 101, 12); perform pg_temp.earlier('closed', 10);
  insert into public.book_periods (workspace_id, period_from, period_to, reason, closed_by_member_id)
  values (pg_temp.u(101), public.workspace_today(pg_temp.u(101)) - 12, public.workspace_today(pg_temp.u(101)) - 5, 'owner', pg_temp.u(201));
  perform pg_temp.bills('closed', 101, 7620, 419, 0, true, 7);
end $$;
select is(pg_temp.worth('closed', 101, 5), '7620/7620', 'a bill dated in a closed month does not change that month');
select is(pg_temp.worth('closed', 101, 4), '8039/8039', 'it counts from the day after it');
do $$ begin perform public.purchase_bill_withdraw(pg_temp.id('bill past'), pg_temp.id('bill before'), pg_temp.u(201), gen_random_uuid()); end $$;
select is(pg_temp.worth('past', 101, 1) || ' ' || pg_temp.worth('past', 101, 0), '8039/8039 7620/7620', 'a withdrawal counts from its own day and leaves the days before it');

-- ── goods sold before the bill ──
update public.profiles set display_name = 'Ana Buyer', company = 'Buyer SAS', legal_id = '12345678900012', street = '1 rue X', city = 'Paris', postal_code = '75001', country_code = 'FR' where id = pg_temp.u(5);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values (pg_temp.u(305), pg_temp.u(104), pg_temp.u(5), false, false, 'active');
do $$ declare v jsonb; begin
  perform pg_temp.orders('sold', 104, 12, 635); perform pg_temp.arrives('sold', 104, 12);
  v := pg_temp.does(104, format($s$select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, '', 'Coffee', %L::jsonb)::text$s$, pg_temp.u(104), pg_temp.u(305),
    jsonb_build_array(jsonb_build_object('description', 'Coffee', 'quantity', '4', 'unit_price', '9.00', 'basis', 'net', 'supply', 'goods', 'item_id', pg_temp.u(304), 'base_quantity', '1',
      'unit', jsonb_build_object('code', 'piece', 'label', 'piece', 'un_ece_code', 'C62')))))::jsonb;
  insert into known values ('sale', (v ->> 'order_id')::uuid);
  perform pg_temp.does(104, format('select public.confirm_customer_order_v1(%L, %L, 1, 1)::text', pg_temp.u(104), pg_temp.id('sale')));
  perform pg_temp.does(104, format('select public.deliver_goods_v1(%L, %L, %L, %L::jsonb, %L)::text', pg_temp.u(104), 'order', pg_temp.id('sale'), (select jsonb_build_array(jsonb_build_object(
    'line_id', r.lines #>> '{0,line_id}', 'quantity', '4')) from public.customer_order_revisions r where r.order_id = pg_temp.id('sale')), gen_random_uuid()));
end $$;
select is((select round(cost)::int from public.sales_contribution_left(pg_temp.u(104), null, pg_temp.id('sale'))), 2540, 'four bags sold before the bill cost the price of the order');
do $$ begin perform pg_temp.bills('sold', 104, 7620, 419, 0); end $$;
select is((select round(cost)::int from public.sales_contribution_left(pg_temp.u(104), null, pg_temp.id('sale'))), 2680, 'with the bill the sale costs what the goods cost: 26.80');

-- ── who may ──
select ok(not has_table_privilege('authenticated', 'public.stock_lot_vat_changes', 'select') and not has_table_privilege('authenticated', 'public.stock_lot_vat_changes', 'insert'),
  'nobody reads or writes the changes but through the functions of the stock');
select ok(not has_function_privilege('authenticated', 'public.stock_order_vat_follow(uuid, date)', 'execute') and not has_function_privilege('authenticated', 'public.stock_lot_vat(uuid)', 'execute')
  and not has_function_privilege('anon', 'public.stock_lot_vat_after(uuid, timestamptz)', 'execute'), 'nor calls the functions that work them out');

select * from finish();
rollback;
