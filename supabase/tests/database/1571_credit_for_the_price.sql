-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A supplier's credit note for the price alone: an amount on the line it corrects, no quantity, no goods. The bill owes less, the goods
-- billed stay billed. The value of goods put away at the price of their order never held what the bill charged above that price; what
-- the credit takes below it lowers every piece of the order once, those still there and those sold. Taking the note back restores every total.
-- NOT RUN here: two sessions that apply and take back one note at once (both hold the lock of the business and the rows).
begin;
select plan(81);

create function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8570-%s', lpad(n::text, 12, '0'))::uuid
$f$;
-- runs a call as a person of business w (1 its owner, 2 a person who may only see the money); a refusal stops the file unless p_may_fail
create function pg_temp.does(w int, p_sql text, p_may_fail boolean default false, who int default 1) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(w * 10 + who), 'role', 'authenticated')::text, true);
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
-- what a refusal says in codes: its state, field and reason
create function pg_temp.code(p text) returns text language sql immutable as $f$
  select case when p like 'ERR %' then concat_ws(' ', substr(p, 5, 5), substring(p from '"field": "([a-z_]+)"'), substring(p from '"reason": "([a-z_]+)"'), substring(p from '"left_cents": ([0-9]+)')) else 'none' end
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'price-credit-' || n || '@deskilo.test', '', now(), now(), now()
  from unnest(array[1011, 1012, 1021, 1022, 1023, 1031]) n;
-- 101 deducts no VAT and said so, 102 charges VAT and sells what it buys, 103 is another business
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, vat_regime, vat_id, feature_flags, invoice_legal)
select pg_temp.u(w), 'Price ' || w, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(w * 10 + 1), 'prod', case when w = 102 then 'vat_registered' else 'exempt' end,
       case when w = 102 then 'FR40303265045' else '' end,
       '{"moneyTab": true, "services": true, "purchases": true, "purchaseOrders": true, "stockManagement": true, "stockReceiving": true, "stockTakeOut": true, "stockReturns": true,
         "goodsDelivery": true, "salesOrders": true, "invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "accountingBook": true,
         "inputVat": true, "vatManagement": true, "vatDeclarations": true, "supplyExpenses": true, "purchaseAnalytics": true}', '{"vat_tax_point": "invoice", "vat_exigibility": "invoice"}'
  from generate_series(101, 103) w;
update public.workspaces set vat_regime_confirmed_at = now() where id in (select pg_temp.u(w) from generate_series(101, 103) w);
update public.workspaces set street = '2 rue Y', city = 'Paris', postal_code = '75002', address = '2 rue Y, 75002 Paris', legal_id = '40303265000045' where id = pg_temp.u(102);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status)
select pg_temp.u(w * 100 + who), pg_temp.u(w), pg_temp.u(w * 10 + who), who = 1, who = 1, 'active'
  from (values (101, 1), (101, 2), (102, 1), (102, 2), (103, 1)) x(w, who);
insert into public.vat_rates (workspace_id, label, percent, category, is_default, active, valid_from) values (pg_temp.u(102), '5.5 %', 5.5, 'S', true, true, '2000-01-01');
insert into public.suppliers (id, workspace_id, supplier_number, name, country_code)
select pg_temp.u(w + 300), pg_temp.u(w), 'S-1', 'Atelier Plume', 'FR' from generate_series(101, 103) w;
insert into public.sites (id, workspace_id, name, legal_id, country_code, is_default)
select pg_temp.u(700), pg_temp.u(102), 'Shop', '40303265000045', 'FR', true where not exists (select 1 from public.sites where workspace_id = pg_temp.u(102));
create function pg_temp.site() returns uuid language sql stable as $f$ select id from public.sites where workspace_id = pg_temp.u(102) order by is_default desc limit 1 $f$;

create temp table known (k text primary key, id uuid);
create function pg_temp.id(p_k text) returns uuid language sql stable as $f$ select id from known where k = p_k $f$;
-- business w orders pieces of an item of its own at a price, perhaps with a rate, and the order is sent
create function pg_temp.orders(p_k text, w int, p_pieces int, p_cents int, p_rate numeric default null) returns void language plpgsql as $f$
declare v uuid := gen_random_uuid();
begin
  insert into known values ('item ' || p_k, gen_random_uuid());
  insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable)
  values (pg_temp.id('item ' || p_k), pg_temp.u(w), 'Book ' || p_k, 2000, true, 'piece', 'none', true);
  insert into public.purchase_orders (id, workspace_id, year, number, supplier_id, state, currency, created_by_member_id)
  select v, pg_temp.u(w), 2026, count(*) + 1, pg_temp.u(w + 300), 'draft', 'EUR', pg_temp.u(w * 100 + 1) from public.purchase_orders where workspace_id = pg_temp.u(w);
  insert into public.purchase_order_lines (workspace_id, order_id, line_no, service_id, quantity, unit, unit_price_cents, vat_rate_percent)
  values (pg_temp.u(w), v, 1, pg_temp.id('item ' || p_k), p_pieces, 'piece', p_cents, p_rate);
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
-- a line of a paper for the item of an order: pieces of it, or (without pieces) the price alone; the amount before VAT, the VAT, what of it is deducted
create function pg_temp.l(p_order text, p_pieces int, p_net int, p_vat int, p_deducts int) returns jsonb language sql stable as $f$
  select jsonb_strip_nulls(jsonb_build_object('description', 'Book', 'service_id', pg_temp.id('item ' || p_order), 'unit', 'piece', 'quantity', p_pieces::text,
    'price_only', case when p_pieces is null then true end, 'net_cents', p_net, 'tax_cents', p_vat, 'gross_cents', p_net + p_vat, 'tax_rate_percent', 5.5,
    'recoverable_tax_cents', p_deducts, 'recognition_kind', 'stock'))
$f$;
-- a draft of a paper of the supplier; with p_of a credit note of that bill
create function pg_temp.drafts(p_k text, w int, p_lines jsonb, p_of text default null, p_days_ago int default 0, p_may_fail boolean default false) returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.does(w, format('select public.save_purchase_draft_v1(%L, %L, 0, %L::jsonb)::text', pg_temp.u(w), gen_random_uuid(), jsonb_strip_nulls(jsonb_build_object(
    'kind', case when p_of is null then 'bill' else 'credit_note' end, 'original_document_id', pg_temp.id(p_of), 'supplier_id', pg_temp.u(w + 300), 'original_reference', p_k,
    'original_date', public.workspace_today(pg_temp.u(w)) - p_days_ago, 'payer_kind', 'unpaid', 'lines', p_lines))), p_may_fail);
  if v not like 'ERR %' then insert into known values (p_k, (v::jsonb ->> 'purchase_id')::uuid); end if;
  return pg_temp.code(v);
end $f$;
-- a bill of an order, approved
create function pg_temp.bills(p_order text, w int, p_lines jsonb, p_days_ago int default 0) returns void language plpgsql as $f$
declare b uuid;
begin
  perform pg_temp.drafts('bill ' || p_order, w, p_lines, null, p_days_ago);
  b := pg_temp.id('bill ' || p_order);
  perform pg_temp.does(w, format('select public.link_purchase_to_order_v1(%L, %L, %L)::text', pg_temp.u(w), b, pg_temp.id(p_order)));
  perform pg_temp.does(w, format('select public.submit_purchase_v1(%L, %L, 1, %L)::text', pg_temp.u(w), b, gen_random_uuid()));
  perform pg_temp.does(w, format('select public.decide_purchase_v1(%L, %L, 1, true, %L, %L)::text', pg_temp.u(w), b, '', gen_random_uuid()));
end $f$;
create function pg_temp.applies(p_k text, w int, p_request uuid default gen_random_uuid()) returns text language sql as $f$
  select pg_temp.does(w, format('select public.apply_supplier_credit_note_v1(%L, %L, 1, %L)::text', pg_temp.u(w), pg_temp.id(p_k), p_request), true)
$f$;
-- a credit note of the bill of an order, drafted and applied: the code of what the server answers
create function pg_temp.credits(p_k text, w int, p_order text, p_lines jsonb, p_days_ago int default 0) returns text language plpgsql as $f$
begin
  perform pg_temp.drafts(p_k, w, p_lines, 'bill ' || p_order, p_days_ago);
  return pg_temp.code(pg_temp.applies(p_k, w));
end $f$;
-- an applied note is taken back
create function pg_temp.takes_back(p_k text, w int, p_reason text default 'Sent by mistake', p_request uuid default gen_random_uuid(), who int default 1) returns text language sql as $f$
  select pg_temp.does(w, format('select public.take_back_supplier_credit_note_v1(%L, %L, 1, %L, %L)::text', pg_temp.u(w), pg_temp.id(p_k), p_reason, p_request), true, who)
$f$;
create function pg_temp.lots(p_k text) returns setof public.stock_lots language sql stable as $f$
  select l.* from public.stock_lots l where l.id in (select a.lot_id from public.stock_receipt_allocations a join public.purchase_order_lines o on o.id = a.order_line_id where o.order_id = pg_temp.id(p_k))
$f$;
-- the lots of an order: what they cost, the price part and the VAT part a paper added
create function pg_temp.cost(p_k text) returns text language sql stable as $f$
  select string_agg(l.total_cost_minor || ' (' || (select sum(c.price_minor) || ' ' || sum(c.amount_minor) from public.stock_lot_vat_changes c where c.lot_id = l.id) || ')', ', ' order by l.created_datetime, l.total_cost_minor, l.id)
    from pg_temp.lots(p_k) l
$f$;
create function pg_temp.owes(p_order text) returns text language sql stable as $f$
  select concat_ws(' ', o.state, o.amount_cents - coalesce((select sum(a.amount_cents) from public.purchase_settlement_allocations a where a.obligation_id = o.id), 0))
    from public.purchase_obligations o where o.purchase_id = pg_temp.id('bill ' || p_order)
$f$;
create function pg_temp.lines_of(p_k text) returns text language sql stable as $f$
  select string_agg(concat_ws(' ', trim_scale(l.quantity), l.price_only, l.net_cents, l.tax_cents), ', ' order by l.line_no) from public.purchase_lines l where l.purchase_id = pg_temp.id(p_k)
$f$;
-- pieces of the item are sold and delivered to the buyer of 102
create function pg_temp.sells(p_k text, p_order text, p_pieces int) returns void language plpgsql as $f$
declare v jsonb;
begin
  v := pg_temp.does(102, format($s$select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, '', 'Books', %L::jsonb)::text$s$, pg_temp.u(102), pg_temp.u(805),
    jsonb_build_array(jsonb_build_object('description', 'Book', 'quantity', p_pieces::text, 'unit_price', '20.00', 'basis', 'net', 'supply', 'goods', 'item_id', pg_temp.id('item ' || p_order), 'base_quantity', '1',
      'unit', jsonb_build_object('code', 'piece', 'label', 'piece', 'un_ece_code', 'C62')))))::jsonb;
  insert into known values (p_k, (v ->> 'order_id')::uuid);
  perform pg_temp.does(102, format('select public.confirm_customer_order_v1(%L, %L, 1, 1)::text', pg_temp.u(102), pg_temp.id(p_k)));
  perform pg_temp.does(102, format('select public.deliver_goods_v1(%L, %L, %L, %L::jsonb, %L)::text', pg_temp.u(102), 'order', pg_temp.id(p_k), (select jsonb_build_array(jsonb_build_object(
    'line_id', r.lines #>> '{0,line_id}', 'quantity', p_pieces::text)) from public.customer_order_revisions r where r.order_id = pg_temp.id(p_k)), gen_random_uuid()));
end $f$;
-- what the pieces of a sale cost, and how many went out
create function pg_temp.sale(p_k text) returns text language sql stable as $f$
  select trim_scale(quantity) || ' for ' || round(cost)::int from public.sales_contribution_left(pg_temp.u(102), null, pg_temp.id(p_k))
$f$;
create function pg_temp.map(p_role text, p_code text, p_kind text) returns text language sql as $f$
  select pg_temp.does(102, format('select public.save_book_mapping(%L, %L, %L, (public.save_book_account(%L, %L, null, %L, %L, %L, true, %L, 0) ->> %L)::uuid, %L, 0)::text',
    pg_temp.u(102), pg_temp.site(), p_role, pg_temp.u(102), pg_temp.site(), p_code, p_code, p_kind, 'manual', 'id', '2020-01-01'))
$f$;
create function pg_temp.postings() returns jsonb language sql as $f$
  select pg_temp.does(102, format('select public.compute_postings(%L, %L, %L, %L)::text', pg_temp.u(102), pg_temp.site(), '2020-01-01', '2099-12-31'))::jsonb -> 'postings'
$f$;
-- the entries of a paper in the books of 102: role and amount, debits above zero
create function pg_temp.entry(p_k text) returns text language sql as $f$
  select string_agg((p ->> 'kind') || ': ' || (select string_agg((l ->> 'role') || ' ' || ((l ->> 'debit_cents')::bigint - (l ->> 'credit_cents')::bigint), ', ' order by l ->> 'role')
           || case when (select sum((l ->> 'debit_cents')::bigint - (l ->> 'credit_cents')::bigint) from jsonb_array_elements(p -> 'lines') l) = 0 then ' = balanced' else ' = NOT balanced' end
             from jsonb_array_elements(p -> 'lines') l), '; ')
    from jsonb_array_elements(pg_temp.postings()) p where p ->> 'document_number' = p_k
$f$;
create function pg_temp.vat() returns bigint language sql as $f$
  select coalesce(sum(gross_cents - net_cents), 0)::bigint from public.vat_input_amounts(pg_temp.u(102), '2020-01-01', '2099-12-31')
$f$;
-- every total one note could move in 102: the bill, the goods, the sale, the books, the VAT to deduct and what a piece costs in the report
create function pg_temp.totals(p_order text, p_sale text) returns jsonb language sql as $f$
  select jsonb_build_object('bill', pg_temp.owes(p_order), 'goods', pg_temp.cost(p_order), 'stock', pg_temp.worth(p_order, 102, 0), 'sale', pg_temp.sale(p_sale),
    'books', (select jsonb_object_agg(x.role, x.cents) from (select l ->> 'role' as role, sum((l ->> 'debit_cents')::bigint - (l ->> 'credit_cents')::bigint) as cents
                from jsonb_array_elements(pg_temp.postings()) p, jsonb_array_elements(p -> 'lines') l group by 1) x),
    'vat', pg_temp.vat(), 'credits', pg_temp.does(102, format('select public.supplier_credits_v1(%L)::text', pg_temp.u(102))),
    'margin', (pg_temp.does(102, format('select public.kpi_item_margins(%L, %L, %L)::text', pg_temp.u(102), to_char(public.workspace_today(pg_temp.u(102)), 'YYYY-MM'), to_char(public.workspace_today(pg_temp.u(102)), 'YYYY-MM')))::jsonb -> 'unit_prices' -> 'cost_minor'))
$f$;
create function pg_temp.page(p_k text, w int) returns jsonb language sql as $f$
  select pg_temp.does(w, format('select public.purchase_detail_v1(%L, %L)::text', pg_temp.u(w), pg_temp.id(p_k)))::jsonb
$f$;
create temp table before (k text primary key, v jsonb);

insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values (pg_temp.u(805), pg_temp.u(102), pg_temp.u(1031), false, false, 'active');
update public.profiles set display_name = 'Ana Buyer', company = 'Buyer SAS', legal_id = '12345678900012', street = '1 rue X', city = 'Paris', postal_code = '75001', country_code = 'FR' where id = pg_temp.u(1031);
do $$ begin
  perform pg_temp.map('customers', '411', 'asset'), pg_temp.map('bank', '512', 'asset'), pg_temp.map('revenue', '706', 'income'), pg_temp.map('vat_output', '44571', 'liability'),
    pg_temp.map('expenses', '606', 'expense'), pg_temp.map('purchases_goods', '607', 'expense'), pg_temp.map('suppliers', '401', 'liability'), pg_temp.map('vat_input', '44566', 'asset');
end $$;

-- ── five books billed at 13.00 against an order at 12.00, and 5.00 credited ──
do $$ begin
  perform pg_temp.orders('dear', 102, 5, 1200, 5.5); perform pg_temp.arrives('dear', 102, 5);
  perform pg_temp.bills('dear', 102, jsonb_build_array(pg_temp.l('dear', 5, 6500, 358, 358)));
end $$;
select is(pg_temp.owes('dear'), 'held 6858', 'the bill is above the order: it waits');
select is(pg_temp.credits('dear credit', 102, 'dear', jsonb_build_array(pg_temp.l('dear', null, 500, 28, 28))), 'none', 'the credit note for the price is applied');
select is(pg_temp.owes('dear'), 'open 6330', 'the bill owes 5.28 less, and agrees with the order');
select is(pg_temp.cost('dear'), '6000 (0 0)', 'the stock holds five books worth 12.00 each');
select is(pg_temp.worth('dear', 102, 0), '6000/6000', 'and its value says so');
select is(pg_temp.lines_of('dear credit'), '0 t 500 28', 'the credit note names no quantity');
select is(pg_temp.lines_of('bill dear'), '5 f 6500 358', 'the bill keeps the five it charged');
select is(pg_temp.entry('dear credit'), 'supplier_credit_note: purchases_goods -500, suppliers 528, vat_input -28 = balanced', 'the books take 5.00 from the purchases and 0.28 from the VAT, and the entry balances');
select is(pg_temp.vat(), 330::bigint, 'the VAT to deduct is that of the bill less that of the note');
select is((pg_temp.page('dear credit', 102) -> 'lines' -> 0) - 'line_no' @> '{"price_only": true, "quantity": 0, "net_cents": 500}', true, 'the page of the note is told that the line is for the price');
select is(pg_temp.page('bill dear', 102) #> '{credit_notes,0,lines,0}' @> '{"price_only": true, "quantity": 0, "net_cents": 500, "gross_cents": 528}', true, 'and so is the page of the bill, with the amount before VAT');
select is(pg_temp.page('dear credit', 102) -> 'credit_goods', '{"on_hand_minor": 0, "gone_minor": 0, "above_order_cents": 500}'::jsonb, 'the note takes back what was above the order: the value of the goods stays');
select is(pg_temp.page('bill dear', 102) -> 'credit_goods', 'null'::jsonb, 'a bill says nothing of the kind');

-- ── two of the five sold before the credit ──
do $$ begin
  perform pg_temp.orders('part sold', 102, 5, 1200, 5.5); perform pg_temp.arrives('part sold', 102, 5);
  perform pg_temp.bills('part sold', 102, jsonb_build_array(pg_temp.l('part sold', 5, 6500, 358, 358)));
  perform pg_temp.sells('sale', 'part sold', 2);
end $$;
insert into before select 'part sold', pg_temp.totals('part sold', 'sale');
select is(pg_temp.worth('part sold', 102, 0) || ', ' || pg_temp.sale('sale'), '3600/3600, 2 for 2400', 'three books are on hand and two were sold, each at the 12.00 of the order');
select is(pg_temp.credits('part sold credit', 102, 'part sold', jsonb_build_array(pg_temp.l('part sold', null, 500, 28, 28))), 'none', 'the 5.00 are credited after the sale');
select is(pg_temp.worth('part sold', 102, 0) || ', ' || pg_temp.sale('sale'), '3600/3600, 2 for 2400', 'the goods on hand and the goods sold cost what they did, and two stay delivered');
select is(pg_temp.owes('part sold'), 'open 6330', 'the bill owes 5.28 less');
select is(pg_temp.entry('part sold credit'), 'supplier_credit_note: purchases_goods -500, suppliers 528, vat_input -28 = balanced', 'the 5.00 are in the books once: what was bought and what the goods cost are both 60.00');
select is(pg_temp.totals('part sold', 'sale') ->> 'margin', ((select v ->> 'margin' from before where k = 'part sold')::int - 500)::text, 'and once in the report of what the items cost');
select is(pg_temp.code(pg_temp.takes_back('part sold credit', 102)), 'none', 'the note is taken back');
select is(pg_temp.totals('part sold', 'sale'), (select v from before where k = 'part sold'), 'and every total is what it was before the note, the hold of the bill too');

-- ── the credit goes below the price of the order ──
do $$ begin
  perform pg_temp.orders('rebate', 102, 5, 1300, 5.5); perform pg_temp.arrives('rebate', 102, 5);
  perform pg_temp.bills('rebate', 102, jsonb_build_array(pg_temp.l('rebate', 5, 6500, 358, 358)));
  perform pg_temp.sells('rebate sale', 'rebate', 2);
end $$;
insert into before select 'rebate', pg_temp.totals('rebate', 'rebate sale');
select is(pg_temp.worth('rebate', 102, 0) || ', ' || pg_temp.sale('rebate sale'), '3900/3900, 2 for 2600', 'the bill agreed with the order: 13.00 a book, on hand and sold');
select is(pg_temp.credits('rebate credit', 102, 'rebate', jsonb_build_array(pg_temp.l('rebate', null, 500, 28, 28))), 'none', '5.00 are credited');
select is(pg_temp.cost('rebate'), '6000 (-500 0)', 'the five books cost 60.00 now: 5.00 less, and none of the VAT that is deducted');
select is(pg_temp.worth('rebate', 102, 0) || ', ' || pg_temp.sale('rebate sale'), '3600/3600, 2 for 2400', '3.00 of it with the three on hand and 2.00 with the two sold: 5.00 in all, once');
select is(pg_temp.page('rebate credit', 102) -> 'credit_goods', '{"on_hand_minor": 300, "gone_minor": 200, "above_order_cents": 0}'::jsonb, 'the page of the note says both shares');
select is(pg_temp.does(102, format('select public.stock_goods_trace_v1(%L, %L)::text', pg_temp.u(102), (select a.movement_id from public.stock_receipt_allocations a join pg_temp.lots('rebate') l on l.id = a.lot_id)))::jsonb
  #> '{traces,0,lot,cost}' @> '{"total_cost_minor": 6000, "vat_minor": 0, "price_credit_minor": 500}', true, 'the page of the goods is told how much the supplier took off the price');
select is(pg_temp.code(pg_temp.takes_back('rebate credit', 102)), 'none', 'the rebate is taken back');
select is(pg_temp.totals('rebate', 'rebate sale'), (select v from before where k = 'rebate'), 'and every total is back');
select is(pg_temp.cost('rebate'), '6500 (0 0)', 'the five books cost 65.00 again');

-- ── the VAT that cannot be deducted, apart from the price ──
do $$ begin
  perform pg_temp.orders('exempt', 101, 5, 1300, 5.5); perform pg_temp.arrives('exempt', 101, 5);
  perform pg_temp.bills('exempt', 101, jsonb_build_array(pg_temp.l('exempt', 5, 6500, 358, 0)));
end $$;
select is(pg_temp.cost('exempt'), '6858 (0 358)', 'a business that deducts no VAT has it in the cost of the goods');
do $$ begin perform pg_temp.credits('exempt credit', 101, 'exempt', jsonb_build_array(pg_temp.l('exempt', null, 500, 28, 0))); end $$;
select is(pg_temp.cost('exempt'), '6330 (-500 330)', 'the note takes 5.00 from the price and 0.28 from the VAT, each on its own');
do $$ begin perform pg_temp.takes_back('exempt credit', 101); end $$;
select is(pg_temp.cost('exempt'), '6858 (0 358)', 'and gives both back');
do $$ begin
  perform pg_temp.orders('exempt dear', 101, 5, 1200, 5.5); perform pg_temp.arrives('exempt dear', 101, 5);
  perform pg_temp.bills('exempt dear', 101, jsonb_build_array(pg_temp.l('exempt dear', 5, 6500, 358, 0)));
  perform pg_temp.credits('exempt dear credit', 101, 'exempt dear', jsonb_build_array(pg_temp.l('exempt dear', null, 500, 28, 0)));
end $$;
select is(pg_temp.cost('exempt dear'), '6330 (0 330)', 'above the order nothing but the VAT follows the bill: 60.00 and 3.30');
-- a business that charges no VAT and names no rate enters what it pays, VAT included
do $$ begin
  perform pg_temp.orders('paid', 101, 5, 1372); perform pg_temp.arrives('paid', 101, 5);
  perform pg_temp.bills('paid', 101, jsonb_build_array(pg_temp.l('paid', 5, 6502, 358, 0)));
  perform pg_temp.credits('paid credit', 101, 'paid', jsonb_build_array(pg_temp.l('paid', null, 500, 28, 0)));
end $$;
select is(pg_temp.cost('paid'), '6332 (-528 0)', 'a price with the VAT in it falls by the whole amount of the note');
-- what can be deducted is said later
do $$ begin
  perform pg_temp.orders('later', 101, 5, 1300, 5.5); perform pg_temp.arrives('later', 101, 5);
  perform pg_temp.bills('later', 101, jsonb_build_array(pg_temp.l('later', 5, 6500, 358, 0)));
  perform pg_temp.credits('later credit', 101, 'later', jsonb_build_array(pg_temp.l('later', null, 500, 28, null)));
end $$;
select is(pg_temp.cost('later'), '6330 (-500 330)', 'while a note does not say what can be deducted, the VAT of the goods follows their price');
do $$ begin perform pg_temp.does(101, format('select public.qualify_purchase_tax_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), gen_random_uuid(), pg_temp.id('later credit'),
  '[{"line_no": 1, "tax_rate_percent": 5.5, "tax_cents": 28, "recoverable_tax_cents": 28}]')); end $$;
select is(pg_temp.cost('later'), '6358 (-500 358)', 'once it is said, it follows the note');

-- the first of two notes was applied before the second: one transaction has one moment for both
create function pg_temp.before_now(p_k text) returns void language plpgsql as $f$
begin
  set constraints all immediate;
  alter table public.purchase_documents disable trigger user;
  update public.purchase_documents set decided_at = decided_at - interval '1 hour' where id = pg_temp.id(p_k);
  alter table public.purchase_documents enable trigger user;
end $f$;

-- ── more than one note, and both kinds in one ──
do $$ begin
  perform pg_temp.orders('twice', 102, 5, 1200, 5.5); perform pg_temp.arrives('twice', 102, 5);
  perform pg_temp.bills('twice', 102, jsonb_build_array(pg_temp.l('twice', 5, 6500, 358, 358)));
  perform pg_temp.credits('twice 1', 102, 'twice', jsonb_build_array(pg_temp.l('twice', null, 300, 17, 17)));
end $$;
select is(pg_temp.owes('twice'), 'held 6541', '3.00 of the 5.00 are not enough: the bill still waits');
do $$ begin perform pg_temp.before_now('twice 1'); end $$;
select is(pg_temp.credits('twice 2', 102, 'twice', jsonb_build_array(pg_temp.l('twice', null, 300, 17, 17))), 'none', 'a second credit on the same line is applied');
select is(pg_temp.owes('twice') || ', ' || pg_temp.cost('twice'), 'open 6224, 5900 (-100 0)', 'of the 6.00 in all, 5.00 were above the order, and 1.00 goes from the goods');
select is(pg_temp.page('twice 1', 102) -> 'credit_goods', '{"on_hand_minor": 0, "gone_minor": 0, "above_order_cents": 300}'::jsonb, 'the first note took back what was above the order');
select is(pg_temp.page('twice 2', 102) -> 'credit_goods', '{"on_hand_minor": 100, "gone_minor": 0, "above_order_cents": 200}'::jsonb, 'the second the rest of it, and 1.00 of the goods');
select is(pg_temp.credits('twice 3', 102, 'twice', jsonb_build_array(pg_temp.l('twice', null, 5901, 325, 325))), 'DKG11 lines too_much 6224', 'more than is left of the bill is refused, and what is left is said');
do $$ begin
  perform pg_temp.orders('two lines', 102, 5, 1300, 5.5); perform pg_temp.arrives('two lines', 102, 5);
  perform pg_temp.bills('two lines', 102, jsonb_build_array(pg_temp.l('two lines', 5, 6500, 358, 358),
    '{"description": "Shipping", "gross_cents": 10550, "net_cents": 10000, "tax_cents": 550, "tax_rate_percent": 5.5, "recoverable_tax_cents": 550, "recognition_kind": "operating"}'::jsonb));
end $$;
select is(pg_temp.credits('line over', 102, 'two lines', jsonb_build_array(pg_temp.l('two lines', null, 6501, 358, 358))), 'DKG11 lines too_much 6858', 'more than is left of the line is refused where the bill has more');
select is(pg_temp.credits('shipping credit', 102, 'two lines', '[{"description": "Shipping", "price_only": true, "gross_cents": 1055, "net_cents": 1000, "tax_cents": 55, "tax_rate_percent": 5.5, "recoverable_tax_cents": 55, "recognition_kind": "operating"}]'),
  'none', 'the price of a line without an item is credited too');
select is(pg_temp.lines_of('shipping credit') || ', ' || pg_temp.cost('two lines'), '0 t 1000 55, 6500 (0 0)', 'and leaves the goods beside it as they are');
do $$ begin
  perform pg_temp.orders('both', 102, 5, 1300, 5.5); perform pg_temp.arrives('both', 102, 4);
  perform pg_temp.bills('both', 102, jsonb_build_array(pg_temp.l('both', 5, 6500, 358, 358)));
end $$;
select is(pg_temp.credits('both credit', 102, 'both', jsonb_build_array(pg_temp.l('both', 1, 1300, 72, 72), pg_temp.l('both', null, 400, 22, 22))), 'none', 'one note takes back a book that never came and 4.00 of the price of the others');
select is(pg_temp.lines_of('both credit') || ', ' || pg_temp.owes('both'), '1 f 1300 72, 0 t 400 22, held 5064', 'it names one book and one amount');
select is(pg_temp.cost('both'), '4800 (-400 0)', 'the four that came share the 4.00 and nothing of the 13.00');
do $$ begin perform pg_temp.arrives('both', 102, 1); end $$;
select is((select sum(total_cost_minor)::int from pg_temp.lots('both')), 6100, 'the fifth that comes after all takes a share of the 4.00 and adds none: five at 13.00 less 4.00');
do $$ begin perform pg_temp.takes_back('both credit', 102); end $$;
select is((select sum(total_cost_minor)::int from pg_temp.lots('both')), 6500, 'and all five get it back');

-- ── pieces that went back to the supplier ──
do $$ begin
  perform pg_temp.orders('sent back', 102, 5, 1300, 5.5); perform pg_temp.arrives('sent back', 102, 5);
  perform pg_temp.bills('sent back', 102, jsonb_build_array(pg_temp.l('sent back', 5, 6500, 358, 358)));
  perform pg_temp.does(102, format('select public.stock_return_v1(%L, gen_random_uuid(), gen_random_uuid(), ''supplier'', %L)::text', pg_temp.u(102), jsonb_build_array(jsonb_build_object(
    'return_line_id', gen_random_uuid(), 'quantity', '2', 'source_movement_id', (select a.movement_id from public.stock_receipt_allocations a where a.item_id = pg_temp.id('item sent back')),
    'location', (select id from public.stock_locations where workspace_id = pg_temp.u(102) and code = 'MAIN')))));
end $$;
select is(pg_temp.credits('sent back credit', 102, 'sent back', jsonb_build_array(pg_temp.l('sent back', 2, 2600, 143, 143), pg_temp.l('sent back', null, 300, 17, 17))), 'none', 'a note takes back two books that were sent back and 3.00 of the price of the three that stay');
select is(pg_temp.page('sent back credit', 102) -> 'credit_goods', '{"on_hand_minor": 300, "gone_minor": 0, "above_order_cents": 0}'::jsonb, 'the three that stay take the 3.00, and nobody sold or used any');

-- ── pieces credited after their price ──
do $$ begin
  perform pg_temp.orders('price first', 102, 5, 1300, 5.5); perform pg_temp.arrives('price first', 102, 5);
  perform pg_temp.bills('price first', 102, jsonb_build_array(pg_temp.l('price first', 5, 6500, 358, 358),
    '{"description": "Shipping", "gross_cents": 10550, "net_cents": 10000, "tax_cents": 550, "tax_rate_percent": 5.5, "recoverable_tax_cents": 550, "recognition_kind": "operating"}'::jsonb));
  perform pg_temp.credits('price first credit', 102, 'price first', jsonb_build_array(pg_temp.l('price first', null, 500, 28, 28)));
end $$;
select is(pg_temp.credits('all pieces', 102, 'price first', jsonb_build_array(pg_temp.l('price first', 5, 6500, 358, 358))), 'DKG11 lines too_much 6330', 'five books at the billed price are more than is left of them');
select is(pg_temp.credits('left pieces', 102, 'price first', jsonb_build_array(pg_temp.l('price first', 5, 6000, 330, 330))), 'none', 'at what is left they are credited');

-- ── goods that arrive after the credit, several lots, rounding ──
do $$ begin
  perform pg_temp.orders('lots', 102, 3, 333, 5.5); perform pg_temp.arrives('lots', 102, 1);
  perform pg_temp.bills('lots', 102, jsonb_build_array(pg_temp.l('lots', 3, 999, 55, 55)));
  perform pg_temp.credits('lots credit', 102, 'lots', jsonb_build_array(pg_temp.l('lots', null, 100, 6, 6)));
end $$;
select is(pg_temp.cost('lots'), '300 (-33 0)', 'the one that is there takes its third');
do $$ begin perform pg_temp.arrives('lots', 102, 1); perform pg_temp.arrives('lots', 102, 1); end $$;
select is((select sum(total_cost_minor)::int from pg_temp.lots('lots')), 899, 'the others take theirs as they arrive: 1.00 in all, no cent lost or made');
do $$ begin
  perform pg_temp.orders('typed', 102, 5, 1300, 5.5); perform pg_temp.arrives('typed', 102, 5, '{"state": "known", "total_cost_minor": "7000"}');
  perform pg_temp.bills('typed', 102, jsonb_build_array(pg_temp.l('typed', 5, 6500, 358, 358)));
  perform pg_temp.credits('typed credit', 102, 'typed', jsonb_build_array(pg_temp.l('typed', null, 500, 28, 28)));
end $$;
select is((select total_cost_minor::int from pg_temp.lots('typed')), 7000, 'a cost somebody typed is never changed');
select is(pg_temp.page('typed credit', 102) -> 'credit_goods', '{"on_hand_minor": 0, "gone_minor": 0, "above_order_cents": 0}'::jsonb, 'and the page says that the goods keep their value');

-- ── the value of the stock on an earlier day ──
do $$ begin
  perform pg_temp.orders('past', 102, 5, 1300, 5.5); perform pg_temp.arrives('past', 102, 5); perform pg_temp.earlier('past', 10);
  perform pg_temp.bills('past', 102, jsonb_build_array(pg_temp.l('past', 5, 6500, 358, 358)), 8);
  perform pg_temp.credits('past credit', 102, 'past', jsonb_build_array(pg_temp.l('past', null, 500, 28, 28)), 3);
end $$;
select is(pg_temp.worth('past', 102, 4) || ' ' || pg_temp.worth('past', 102, 3), '6500/6500 6000/6000', 'the goods are worth less from the day of the note on');
do $$ begin perform pg_temp.takes_back('past credit', 102); end $$;
select is(pg_temp.worth('past', 102, 1) || ' ' || pg_temp.worth('past', 102, 0), '6000/6000 6500/6500', 'the taking back counts from its own day');

-- ── a credit by the pieces is what it was ──
do $$ begin
  perform pg_temp.orders('pieces', 102, 5, 1300, 5.5); perform pg_temp.arrives('pieces', 102, 5);
  perform pg_temp.bills('pieces', 102, jsonb_build_array(pg_temp.l('pieces', 5, 6500, 358, 358)));
end $$;
select is(pg_temp.credits('pieces credit', 102, 'pieces', jsonb_build_array(pg_temp.l('pieces', 2, 2600, 143, 143))), 'none', 'an app that sends a quantity goes on with it');
select is(pg_temp.lines_of('pieces credit') || ', ' || pg_temp.cost('pieces'), '2 f 2600 143, 6500 (0 0)', 'the note names the two books, and the goods keep what a piece costs');
select is((pg_temp.page('pieces credit', 102) -> 'credit_goods')::text, 'null', 'and nothing is said of a price');

-- ── what is not a credit of the price ──
select is(pg_temp.drafts('price on a bill', 102, jsonb_build_array(pg_temp.l('dear', null, 500, 28, 28)), null, 0, true), 'DKG11 price_only not_a_credit_note', 'a bill has no line for the price alone');
select is(pg_temp.code(pg_temp.does(102, format('select public.save_purchase_draft_v1(%L, %L, 0, %L::jsonb)::text', pg_temp.u(102), gen_random_uuid(), jsonb_build_object('kind', 'credit_note',
  'original_document_id', pg_temp.id('bill dear'), 'supplier_id', pg_temp.u(402), 'original_reference', 'nothing', 'payer_kind', 'unpaid', 'lines', jsonb_build_array(pg_temp.l('dear', null, 0, 0, 0)))), true)),
  'DKG11 gross not_positive', 'nor is nothing a price that is credited');

-- ── taking back: once, with a reason, by whoever may apply, and not after it was used ──
select is(pg_temp.code(pg_temp.takes_back('dear credit', 102, '  ')), 'DKG11 reason missing', 'a reason is said');
select is(pg_temp.code(pg_temp.takes_back('dear credit', 102, 'No', gen_random_uuid(), 2)), 'DKN01', 'a person who decides no purchases takes nothing back');
select is(pg_temp.code(pg_temp.does(103, format('select public.take_back_supplier_credit_note_v1(%L, %L, 1, %L, %L)::text', pg_temp.u(103), pg_temp.id('dear credit'), 'No', gen_random_uuid()), true)), 'DKG11 purchase unknown', 'nor does another business');
select is(pg_temp.code(pg_temp.does(102, format('select public.take_back_supplier_credit_note_v1(%L, %L, 1, %L, %L)::text', pg_temp.u(102), pg_temp.id('bill dear'), 'No', gen_random_uuid()), true)), 'DKG11 kind not_a_credit_note', 'a bill is not taken back like this');
select is(pg_temp.takes_back('dear credit', 102, 'Wrong bill', pg_temp.u(9001)), pg_temp.takes_back('dear credit', 102, 'Wrong bill', pg_temp.u(9001)), 'the same request twice has one effect and one answer');
select is(pg_temp.code(pg_temp.takes_back('dear credit', 102)), 'DKD01', 'and a note that was taken back is not taken back again');
select is((select concat_ws(' ', d.state, d.decision_reason, d.decided_by_member_id = pg_temp.u(10201)) from public.purchase_documents d where d.id = pg_temp.id('dear credit')), 'cancelled Wrong bill t', 'the note stays, with who took it back and why');
select is(pg_temp.owes('dear') || ', ' || coalesce(pg_temp.entry('dear credit'), 'no entry'), 'held 6858, no entry', 'the bill owes all of it and waits again, and the books have the bill alone');
-- a bill that was paid: the supplier owes the credit
do $$ begin
  perform pg_temp.orders('paid first', 102, 5, 1300, 5.5); perform pg_temp.arrives('paid first', 102, 5);
  perform pg_temp.bills('paid first', 102, jsonb_build_array(pg_temp.l('paid first', 5, 6500, 358, 358)));
  perform pg_temp.does(102, format('select public.record_supplier_payment_v1(%L, %L, 6858, %s, %L, %L)::text', pg_temp.u(102), o.id, o.revision, gen_random_uuid(), public.workspace_today(pg_temp.u(102))))
     from public.purchase_obligations o where o.purchase_id = pg_temp.id('bill paid first');
  perform pg_temp.credits('owed', 102, 'paid first', jsonb_build_array(pg_temp.l('paid first', null, 500, 28, 28)));
  perform pg_temp.orders('next', 102, 5, 1300, 5.5); perform pg_temp.arrives('next', 102, 5);
  perform pg_temp.bills('next', 102, jsonb_build_array(pg_temp.l('next', 5, 6500, 358, 358)));
  insert into known select 'use', (pg_temp.does(102, format('select public.use_supplier_credit_v1(%L, %L, %L, %s, 100, %L)::text', pg_temp.u(102), c.id, o.id, o.revision, gen_random_uuid()))::jsonb ->> 'allocation_id')::uuid
    from public.purchase_supplier_credits c, public.purchase_obligations o where c.credit_document_id = pg_temp.id('owed') and o.purchase_id = pg_temp.id('bill next');
end $$;
select is(pg_temp.code(pg_temp.takes_back('owed', 102)), 'DKG11 credit used', 'a credit of which a part was used is not taken back');
do $$ begin perform pg_temp.does(102, format('select public.reverse_purchase_allocation_v1(%L, %L, %s, %L, %L)::text', pg_temp.u(102), pg_temp.id('use'), o.revision, 'Not here', gen_random_uuid()))
  from public.purchase_obligations o where o.purchase_id = pg_temp.id('bill next'); end $$;
select is(pg_temp.code(pg_temp.takes_back('owed', 102)), 'none', 'once the use is taken back, the note can be');
select is((select public.purchase_supplier_credit_left(c.id) from public.purchase_supplier_credits c where c.credit_document_id = pg_temp.id('owed')) || ' ' ||
  (pg_temp.does(102, format('select public.supplier_credits_v1(%L)::text', pg_temp.u(102)))::jsonb -> 'rows')::text, '0 []', 'the supplier owes nothing any more, and no list says so');
-- a closed month keeps its entries
do $$ begin
  perform pg_temp.orders('closed', 102, 5, 1300, 5.5); perform pg_temp.arrives('closed', 102, 5);
  perform pg_temp.bills('closed', 102, jsonb_build_array(pg_temp.l('closed', 5, 6500, 358, 358)), 60);
  perform pg_temp.credits('closed credit', 102, 'closed', jsonb_build_array(pg_temp.l('closed', null, 500, 28, 28)), 50);
  insert into public.book_periods (workspace_id, period_from, period_to, reason, closed_by_member_id)
  values (pg_temp.u(102), public.workspace_today(pg_temp.u(102)) - 70, public.workspace_today(pg_temp.u(102)) - 40, 'owner', pg_temp.u(10201));
end $$;
select is(left(pg_temp.takes_back('closed credit', 102), 9), 'ERR DKB08', 'a note of a closed month stays in it');
-- another person who decides purchases is there now: nobody takes back alone what they captured themselves
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values (pg_temp.u(10203), pg_temp.u(102), pg_temp.u(1023), false, true, 'active');
select is(substr(pg_temp.takes_back('lots credit', 102), 5, 5), 'DKX11', 'who captured the note needs another person to take it back');
select is(pg_temp.code(pg_temp.takes_back('lots credit', 102, 'Wrong', gen_random_uuid(), 3)), 'none', 'and the other person may');

-- ── who may ──
select ok(not has_function_privilege('authenticated', 'public.stock_price_credits(uuid, uuid)', 'execute') and not has_function_privilege('anon', 'public.take_back_supplier_credit_note_v1(uuid, uuid, integer, text, uuid)', 'execute')
  and not has_function_privilege('authenticated', 'public.purchase_credit_goods_json(uuid)', 'execute') and not has_function_privilege('authenticated', 'public.stock_lot_price_change(uuid)', 'execute'),
  'the functions that work it out are called by the commands and the pages alone');

select * from finish();
rollback;
