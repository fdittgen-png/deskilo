-- SPDX-License-Identifier: AGPL-3.0-or-later
-- An item made of others on the documents: an invoice, a delivery from an invoice and from an accepted quote, a credit
-- note with its goods and a void move its components, in parts that together are the whole. Rolled back.
begin;
select plan(27);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.run_as(p_user uuid, p_sql text) returns text language plpgsql as $f$
declare v text; d text; h text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
    set constraints all immediate;
    set constraints all deferred;
  exception when others then
    get stacked diagnostics d = pg_exception_detail, h = pg_exception_hint;
    perform set_config('r.hint', coalesce(h, ''), false);
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '') || ' (' || sqlerrm || ')';
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
create or replace function pg_temp.place(p_code text) returns uuid language sql stable as $f$
  select id from public.stock_locations where workspace_id = pg_temp.u(101) and (code = p_code or kind = p_code)
   order by (code = p_code) desc, created_datetime limit 1
$f$;
-- The reads are volatile on purpose: they must see what a command run earlier in the same statement wrote.
create or replace function pg_temp.on_hand(p_item int) returns text language sql as $f$
  select trim_scale(coalesce(sum(quantity), 0))::text from public.stock_balances
   where item_id = pg_temp.u(p_item) and location_id = pg_temp.place('MAIN')
$f$;
-- what MAIN holds of an item, lot by lot
create or replace function pg_temp.lots(p_item int) returns text language sql as $f$
  select coalesce(string_agg(coalesce(l.lot_code, '-') || ':' || trim_scale(b.quantity)::text, ',' order by l.lot_code nulls last), 'nothing')
    from public.stock_balances b left join public.stock_lots l on l.id = b.lot_id
   where b.item_id = pg_temp.u(p_item) and b.location_id = pg_temp.place('MAIN') and b.quantity <> 0
$f$;
-- revision p_rev of what an item is made of, valid from a day: p_parts holds item, quantity, unit and waste
create or replace function pg_temp.made_of(p_id int, p_item int, p_rev int, p_from date, p_parts jsonb, p_variant int default null) returns void language sql as $f$
  insert into public.item_compositions (id, workspace_id, item_id, variant_id, revision, valid_from)
  values (pg_temp.u(p_id), pg_temp.u(101), pg_temp.u(p_item), case when p_variant is not null then pg_temp.u(p_variant) end, p_rev, p_from);
  insert into public.item_composition_parts (workspace_id, composition_id, position, component_item_id, component_variant_id, quantity, unit, waste_percent)
  select pg_temp.u(101), pg_temp.u(p_id), (x.o - 1)::int, pg_temp.u((x.e ->> 0)::int), null, (x.e ->> 1)::numeric, x.e ->> 2, (x.e ->> 3)::numeric
    from jsonb_array_elements(p_parts) with ordinality x (e, o);
$f$;
-- goods received at MAIN, in a lot when p_lot names one
create or replace function pg_temp.receive(p_req int, p_item int, p_qty text, p_lot text default null, p_expires date default null) returns text language sql as $f$
  select split_part(pg_temp.run_as(pg_temp.u(1), format('select public.stock_move_v1(%L, %L, %L::jsonb, ''receipt'')::text', pg_temp.u(101), pg_temp.u(p_req),
    jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('item_id', pg_temp.u(p_item), 'quantity', p_qty, 'from', pg_temp.place('supplier'), 'to', pg_temp.place('MAIN'),
      'new_lot', case when p_lot is not null then jsonb_strip_nulls(jsonb_build_object('code', p_lot, 'total_cost_minor', 1000, 'expires_on', p_expires)) end))))), ' (', 1)
$f$;
-- what MAIN holds of the components: milk, beans lot by lot, cups
create or replace function pg_temp.shelf() returns text language sql as $f$
  select concat_ws(' ', pg_temp.on_hand(302), pg_temp.lots(303), pg_temp.on_hand(304))
$f$;
create or replace function pg_temp.today() returns date language sql stable security definer as $f$
  select public.workspace_today(pg_temp.u(101))
$f$;
create or replace function pg_temp.goods(p_item int, p_qty text) returns jsonb language sql as $f$
  select jsonb_build_array(jsonb_build_object('description', 'Goods', 'quantity', p_qty, 'unit_price', '10', 'basis', 'net', 'supply', 'goods',
    'item_id', pg_temp.u(p_item), 'base_quantity', '1', 'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62')))
$f$;
-- an invoice of one goods line, issued: its id, or what refused it with the hint
create or replace function pg_temp.invoice(p_req int, p_item int, p_qty text) returns text language plpgsql as $f$
declare v_draft text; v_out text;
begin
  v_draft := pg_temp.run_as(pg_temp.u(1), format($q$select public.save_standalone_invoice_draft_v1(%L, null, null, %L, %L, %L, '', '', %L)::text$q$,
    pg_temp.u(101), pg_temp.u(203), pg_temp.today(), pg_temp.today() + 30, pg_temp.goods(p_item, p_qty)));
  if v_draft not like '{%' then return 'draft ' || v_draft; end if;
  v_out := pg_temp.run_as(pg_temp.u(1), format('select public.issue_standalone_invoice_v1(%L, %L, 1, %L)::text', pg_temp.u(101), v_draft::jsonb ->> 'draft_id', pg_temp.u(p_req)));
  if v_out not like '{%' then return split_part(v_out, ' (', 1) || ' ' || current_setting('r.hint'); end if;
  return v_out::jsonb ->> 'invoice_id';
end $f$;
create or replace function pg_temp.id(p_key text) returns uuid language sql stable as $f$
  select case when current_setting(p_key, true) ~ '^[0-9a-f-]{36}$' then current_setting(p_key, true)::uuid end
$f$;
-- a quote of one goods line, sent and accepted: its id
create or replace function pg_temp.accepted(p_item int, p_qty text) returns text language plpgsql as $f$
declare v_q uuid; v text;
begin
  v := pg_temp.run_as(pg_temp.u(1), format($s$select public.save_customer_quote_draft_v1(%L, null, null, %L, null, null, '', '', 'Goods', %L::jsonb)::text$s$,
    pg_temp.u(101), pg_temp.u(203), pg_temp.goods(p_item, p_qty)));
  if v not like '{%' then return v; end if;
  v_q := (v::jsonb ->> 'quote_id')::uuid;
  perform pg_temp.run_as(pg_temp.u(1), format('select public.send_customer_quote_v1(%L, %L, 1, %s)::text', pg_temp.u(101), v_q,
    (select draft_version from public.customer_quote_revisions where quote_id = v_q and revision = 1)));
  perform pg_temp.run_as(pg_temp.u(1), format($s$select public.record_customer_quote_decision_v1(%L, %L, 1, 'accepted', %L, 'email', 'mail')::text$s$,
    pg_temp.u(101), v_q, pg_temp.today()));
  return v_q;
end $f$;
-- a delivery of a quantity of the document's first line: ok and what is left of it, or the refusal and its hint
create or replace function pg_temp.deliver(p_kind text, p_source uuid, p_qty text, p_req int, p_picks jsonb default null) returns text language plpgsql as $f$
declare v text; v_line text;
begin
  v_line := case p_kind when 'invoice' then (select lines -> 0 #>> '{commercial,line_id}' from public.invoices where id = p_source)
    else (select lines -> 0 ->> 'line_id' from public.customer_quote_revisions where quote_id = p_source limit 1) end;
  v := pg_temp.run_as(pg_temp.u(1), format('select public.deliver_goods_v1(%L, %L, %L, %L::jsonb, %L)::text', pg_temp.u(101), p_kind, p_source,
    jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('line_id', v_line, 'quantity', p_qty, 'picks', p_picks))), pg_temp.u(p_req)));
  if v not like '{%' then return replace(split_part(v, ' (', 1), coalesce(v_line, '-'), 'LINE') || ' ' || current_setting('r.hint'); end if;
  return 'ok ' || (v::jsonb #>> '{lines,0,left}');
end $f$;
-- a credit note of a quantity of the invoice's first line, its goods back: ok, or what refused it
create or replace function pg_temp.credit(p_req int, p_invoice uuid, p_qty text) returns text language sql as $f$
  select case when x like '{%' then 'ok' else x end from pg_temp.run_as(pg_temp.u(1),
    format('select public.issue_invoice_credit_note_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), p_invoice, pg_temp.u(p_req), jsonb_build_array(jsonb_build_object(
      'line_id', (select lines -> 0 #>> '{commercial,line_id}' from public.invoices where id = p_invoice), 'quantity', p_qty)))) x
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'composed-916-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address) values
  (pg_temp.u(101), 'Composed documents', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"invoicing": true, "standaloneInvoicing": true, "customerQuotes": true, "billingCustomers": true, "services": true, "stockManagement": true, "stockLots": true, "stockTags": true, "stockReturns": true, "stockRecipes": true, "invoiceCreditNotes": true, "salesOrders": true, "purchases": true, "purchaseOrders": true}',
   '{"admin": ["manageStock"]}', 'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120', '4 avenue de Castelnau, 34120 Pézenas');
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'), (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01');
update public.profiles set display_name = 'Ana Martin', company = 'Martin SAS', street = '1 rue X', postal_code = '75001', city = 'Paris', country_code = 'FR',
       legal_id = '12345678900012' where id = pg_temp.u(3);
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from) values
  (pg_temp.u(801), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01');
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable, tag_mode) values
  (pg_temp.u(301), pg_temp.u(101), 'Dish', 900, true, 'piece', 'none', true, 'none'),
  (pg_temp.u(302), pg_temp.u(101), 'Milk', 100, true, 'kg', 'none', true, 'none'),
  (pg_temp.u(303), pg_temp.u(101), 'Bean', 100, true, 'piece', 'lot', true, 'none'),
  (pg_temp.u(304), pg_temp.u(101), 'Cup', 400, true, 'piece', 'none', true, 'none'),
  (pg_temp.u(305), pg_temp.u(101), 'Plate', 900, true, 'piece', 'lot', true, 'none'),
  (pg_temp.u(309), pg_temp.u(101), 'Basket', 4000, true, 'piece', 'serial', true, 'per_unit'),
  (pg_temp.u(310), pg_temp.u(101), 'Hamper', 6000, true, 'piece', 'none', true, 'none');
delete from public.validation_policies where workspace_id = pg_temp.u(101);
select is(concat_ws(' ', left(pg_temp.receive(901, 302, '10'), 1), left(pg_temp.receive(902, 303, '10', 'F2', pg_temp.today() + 60), 1),
    left(pg_temp.receive(903, 303, '3', 'F1', pg_temp.today() + 30), 1), left(pg_temp.receive(904, 304, '10'), 1), pg_temp.shelf()),
  '{ { { { 10 F1:3,F2:10 10', 'fixture: milk, two lots of beans and cups are received');
select is(left(pg_temp.run_as(pg_temp.u(1), format('select public.stock_move_v1(%L, %L, %L::jsonb, ''receipt'')::text', pg_temp.u(101), pg_temp.u(951),
    jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(309), 'quantity', '1', 'from', pg_temp.place('supplier'), 'to', pg_temp.place('MAIN'),
      'new_lot', jsonb_build_object('code', 'B1', 'total_cost_minor', 1000), 'units', '[{"tag": "E28068940000401561D6B001"}]'::jsonb)))), 1), '{',
  'fixture: a basket is received by its tag');
select pg_temp.made_of(701, 301, 1, pg_temp.today() - 20, '[[302, 0.2, "kg", 10], [303, 2, "piece", 0]]');
select pg_temp.made_of(702, 305, 1, pg_temp.today() - 20, '[[302, 0.2, "kg", 10], [303, 2, "piece", 0]]');
select pg_temp.made_of(703, 310, 1, pg_temp.today() - 20, '[[304, 1, "piece", 0], [309, 1, "piece", 0]]');

-- the invoice takes the goods, and its credit notes bring them back
do $d$ begin perform set_config('r.a', pg_temp.invoice(1001, 301, '5'), false); end $d$;
select is(pg_temp.shelf(), '8.9 F2:3 10', 'issuing an invoice of five dishes takes their milk and beans: ' || current_setting('r.a'));
select is((select count(*) from public.stock_movements where invoice_id = pg_temp.id('r.a') and invoice_line_id is not null and composition_id = pg_temp.u(701)), 3::bigint,
  'each movement names the line of the invoice and the composition');
select is(pg_temp.invoice(1002, 301, '2') || '|' || pg_temp.shelf(), 'ERR DKI01 line_1_stock_not_enough Bean|8.9 F2:3 10', 'a short component refuses the invoice as before and is named; nothing moves');
select is(pg_temp.invoice(1003, 310, '1') || '|' || pg_temp.shelf() || ' ' || pg_temp.on_hand(309), 'ERR DKI01 line_1_stock_pieces Basket|8.9 F2:3 10 1',
  'a component whose pieces nobody named refuses it as unnamed pieces do, and is named');
select pg_temp.made_of(704, 301, 2, pg_temp.today(), '[[304, 1, "piece", 0]]');
select is(pg_temp.credit(1011, pg_temp.id('r.a'), '2') || '|' || pg_temp.shelf(), 'ok|9.34 F1:3,F2:4 10', 'a credit note of two brings back what two of the dishes took, though a dish is a cup by now');
select is(pg_temp.credit(1012, pg_temp.id('r.a'), '3') || '|' || pg_temp.shelf(), 'ok|10 F1:3,F2:10 10', 'the credit note of the rest brings back all that is out');
do $d$ begin perform set_config('r.b', pg_temp.invoice(1021, 305, '1'), false); end $d$;
select is(pg_temp.shelf(), '9.78 F1:1,F2:10 10', 'a plate is invoiced: ' || current_setting('r.b'));
select is(left(pg_temp.run_as(pg_temp.u(1), format('select public.void_invoice(%L)::text', pg_temp.id('r.b'))), 3) = 'ERR', false, 'the invoice is voided');
select is(pg_temp.shelf(), '10 F1:3,F2:10 10', 'and its components are back');

-- with deliveries on, the goods leave with the delivery
update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": true}' where id = pg_temp.u(101);
do $d$ begin perform set_config('r.c', pg_temp.invoice(1031, 305, '3'), false); end $d$;
select is(pg_temp.shelf(), '10 F1:3,F2:10 10', 'an invoice takes nothing out before its delivery: ' || current_setting('r.c'));
select is(pg_temp.run_as(pg_temp.u(1), format('select public.goods_delivery_facts_v1(%L, ''invoice'', %L)::jsonb ->> ''lines''', pg_temp.u(101), pg_temp.id('r.c'))), '{}',
  'a composed line asks for no lot or piece to be named');
select is(pg_temp.deliver('invoice', pg_temp.id('r.c'), '1', 1041, jsonb_build_array(jsonb_build_object('quantity', '1',
    'lot_id', (select id from public.stock_lots where workspace_id = pg_temp.u(101) and lot_code = 'F2')))) || '|' || pg_temp.shelf(),
  'ERR DKJ10 {"pick": 1, "reason": "malformed", "line_id": "LINE"} |10 F1:3,F2:10 10', 'a pick on a composed line is refused');
select is(pg_temp.deliver('invoice', pg_temp.id('r.c'), '1', 1042) || '|' || pg_temp.shelf(), 'ok 2|9.78 F1:1,F2:10 10', 'one plate of the invoice is delivered');
select is(pg_temp.deliver('invoice', pg_temp.id('r.c'), '2', 1043) || '|' || pg_temp.shelf(), 'ok 0|9.34 F2:7 10', 'then the other two');
do $d$ begin perform set_config('r.q', pg_temp.accepted(305, '3'), false); end $d$;
select is(pg_temp.deliver('quote', pg_temp.id('r.q'), '1', 1051) || '|' || pg_temp.shelf(), 'ok 2|9.12 F2:5 10', 'one plate of an accepted quote is delivered: ' || current_setting('r.q'));
select is(pg_temp.deliver('quote', pg_temp.id('r.q'), '2', 1052) || '|' || pg_temp.shelf(), 'ok 0|8.68 F2:1 10', 'then the other two');
select is((select count(*) from public.goods_delivery_movements gm join public.stock_movements m on m.id = gm.movement_id where m.composition_id = pg_temp.u(702)), 9::bigint, 'each movement of these deliveries names the composition');
select is((select string_agg(trim_scale(quantity)::text || ' ' || trim_scale(known)::text, ',') from public.sales_contribution_left(pg_temp.u(101), pg_temp.id('r.q'), null)), '3 0',
  'the margin counts three plates gone, not their milk and beans');
do $d$ begin perform set_config('r.d', pg_temp.invoice(1061, 305, '2'), false); perform set_config('r.s', pg_temp.deliver('invoice', pg_temp.id('r.d'), '2', 1062), false); end $d$;
select matches(current_setting('r.s'), '^ERR DKG03 .* Bean$', 'a short component refuses the delivery and is named');
select is((substring(current_setting('r.s') from '\{.*\}')::jsonb ->> 'have') || ' of ' || (substring(current_setting('r.s') from '\{.*\}')::jsonb ->> 'asked') || '|' || pg_temp.shelf(),
  '1 of 4|8.68 F2:1 10', 'with what is there and what was asked, as before; nothing moves');
do $d$ begin perform set_config('r.e', pg_temp.invoice(1071, 310, '1'), false); end $d$;
select is(pg_temp.deliver('invoice', pg_temp.id('r.e'), '1', 1072) || '|' || pg_temp.shelf() || ' ' || pg_temp.on_hand(309),
  'ERR DKJ11 {"named": "0", "needed": "1", "line_id": "LINE"} Basket|8.68 F2:1 10 1', 'a component whose pieces nobody named refuses the delivery as unnamed pieces do, and is named');
select is(left(pg_temp.run_as(pg_temp.u(1), format('select public.void_invoice(%L)::text', pg_temp.id('r.c'))), 3) = 'ERR', false, 'the delivered invoice is voided');
select is(pg_temp.shelf(), '9.34 F1:3,F2:4 10', 'and what its two deliveries took is back');
do $d$ begin perform set_config('r.f', pg_temp.invoice(1081, 304, '2'), false); end $d$;
select is(pg_temp.deliver('invoice', pg_temp.id('r.f'), '2', 1082) || '|' || pg_temp.on_hand(304) || ' ' || (select count(composition_id) from public.stock_movements where item_id = pg_temp.u(304) and reason = 'sale'),
  'ok 0|8 0', 'a plain item is delivered as itself');

-- an order of a plate and of a cup: only the cup is looked for
do $d$ declare v text; begin
  v := pg_temp.run_as(pg_temp.u(1), format($s$select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, '', 'Goods', %L::jsonb)::text$s$, pg_temp.u(101), pg_temp.u(203),
    pg_temp.goods(305, '3') || pg_temp.goods(304, '1')));
  perform set_config('r.o', case when v like '{%' then v::jsonb ->> 'order_id' else v end, false);
end $d$;
select is((select string_agg(x ->> 'item_id', ',') from jsonb_path_query(pg_temp.run_as(pg_temp.u(1), format('select public.order_supply_v1(%L, %L)::text', pg_temp.u(101), current_setting('r.o')))::jsonb,
    '$.lines[*]') x), pg_temp.u(304)::text, 'what the order still needs names the cup, never the plate: ' || current_setting('r.o'));

select * from finish();
rollback;
