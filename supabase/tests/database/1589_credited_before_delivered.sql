-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5910: goods of which only a part was delivered, and a credit note. What is credited comes first from the pieces that lie
-- here, so nothing comes back that nobody brought, and a piece that was credited before it left is not left to deliver. On an
-- invoice, an order, for an item made of others, for pieces with a tag, for goods that go again. Rolled back.
begin;
select plan(18);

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
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'credited-1589-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address) values
  (pg_temp.u(101), 'Credited deliveries', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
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


update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": true, "salesOrders": true}' where id = pg_temp.u(101);

create temp table doc (k text primary key, id uuid, line text, ord uuid);
-- how a document stands: what is at the customer, the shelf, what is left to deliver and what was credited before it left
create function pg_temp.out_of(p_k text, p_item int) returns text language sql as $f$
  select trim_scale(coalesce(sum(case when t.kind = 'customer' then m.quantity else 0 end - case when f.kind = 'customer' then m.quantity else 0 end), 0))::text
    from public.stock_movements m join public.stock_locations t on t.id = m.to_location_id join public.stock_locations f on f.id = m.from_location_id
   where m.item_id = pg_temp.u(p_item) and public.goods_first_left(pg_temp.u(101), m.id) in (select gm.movement_id from public.goods_deliveries d
     join public.goods_delivery_lines l on l.delivery_id = d.id join public.goods_delivery_movements gm on gm.delivery_line_id = l.id
    where d.source_id in (select id from doc where k = p_k union select ord from doc where k = p_k))
$f$;
create function pg_temp.sold(p_k text, p_item int, p_qty text) returns void language plpgsql as $f$
declare v text := pg_temp.invoice((select 3000 + count(*)::int from doc), p_item, p_qty);
begin
  if v !~ '^[0-9a-f-]{36}$' then raise exception 'setup %: %', p_k, v; end if;
  insert into doc values (p_k, v::uuid, (select lines #>> '{0,commercial,line_id}' from public.invoices where id = v::uuid));
end $f$;
-- a part of the line leaves, or what refused it
create function pg_temp.sends(p_k text, p_qty text, p_picks jsonb default null, p_kind text default 'invoice') returns text language sql as $f$
  select case when x like '{%' then 'left ' || (x::jsonb #>> '{lines,0,left}') else split_part(replace(x, line, 'line'), ' (', 1) end
    from doc d cross join lateral pg_temp.run_as(pg_temp.u(1), format('select public.deliver_goods_v1(%L, %L, %L, %L::jsonb, gen_random_uuid())::text', pg_temp.u(101), p_kind,
      case p_kind when 'order' then d.ord else d.id end, jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('line_id', d.line, 'quantity', p_qty, 'picks', p_picks))))) x
   where d.k = p_k
$f$;
-- a credit note for a part of the line, known by its own name
create function pg_temp.credits(p_k text, p_note text, p_qty text, p_goods jsonb default '{"to": "origin"}') returns text language plpgsql as $f$
declare v text;
begin
  select x into v from doc d cross join lateral pg_temp.run_as(pg_temp.u(1), format('select public.issue_invoice_credit_note_v1(%L, %L, gen_random_uuid(), %L::jsonb, %L, %L)::text',
    pg_temp.u(101), d.id, jsonb_build_array(jsonb_build_object('line_id', d.line, 'quantity', p_qty)), 'Fewer', p_goods)) x where d.k = p_k;
  if v not like '{%' then return split_part(v, ' (', 1); end if;
  insert into doc values (p_note, (v::jsonb ->> 'invoice_id')::uuid);
  return 'ok';
end $f$;
-- what the page of the document reads: what was credited before it left
create function pg_temp.ahead(p_k text, p_kind text default 'invoice') returns text language sql as $f$
  select coalesce(pg_temp.run_as(pg_temp.u(1), format('select public.goods_delivery_facts_v1(%L, %L, %L)::text', pg_temp.u(101), p_kind, case p_kind when 'order' then d.ord else d.id end))::jsonb
    -> 'credited' ->> d.line, '0') from doc d where d.k = p_k
$f$;
-- pieces of the line that came back from the customer by hand, to go again or for good
create function pg_temp.returns(p_k text, p_qty text, p_again boolean) returns text language sql as $f$
  select case when x like '{%' then 'ok' else split_part(x, ' (', 1) end from (select gm.movement_id from doc d join public.goods_deliveries g on g.source_id = d.id
      join public.goods_delivery_lines l on l.delivery_id = g.id join public.goods_delivery_movements gm on gm.delivery_line_id = l.id where d.k = p_k limit 1) s
   cross join lateral pg_temp.run_as(pg_temp.u(1), format('select public.stock_return_v1(%L, gen_random_uuid(), gen_random_uuid(), ''customer'', %L)::text', pg_temp.u(101),
     jsonb_build_array(jsonb_build_object('return_line_id', gen_random_uuid(), 'source_movement_id', s.movement_id, 'location', pg_temp.place('MAIN'), 'quantity', p_qty, 'again', p_again)))) x
$f$;
-- a credit note is cancelled
create function pg_temp.cancels(p_note text) returns text language sql as $f$
  select coalesce(nullif(pg_temp.run_as(pg_temp.u(1), format('select public.void_invoice(%L)::text', id)), ''), 'ok') from doc where k = p_note
$f$;
do $d$ begin perform pg_temp.receive(970, 304, '90'); perform pg_temp.receive(971, 302, '90'); perform pg_temp.receive(972, 303, '90', 'F3', pg_temp.today() + 90); end $d$;

-- ── the four of the issue ──
do $d$ begin perform pg_temp.sold('six', 304, '6'); end $d$;
select is(concat_ws('; ', pg_temp.sends('six', '2'), pg_temp.credits('six', 'six note', '1'), pg_temp.out_of('six', 304) || ' out', pg_temp.ahead('six'), pg_temp.sends('six', '4'), pg_temp.sends('six', '3')),
  'left 4; ok; 2 out; 1; ERR DKJ03 line:3; left 0', 'of 6 with 2 delivered one is credited: nothing comes back and 3 are left');
do $d$ begin perform pg_temp.sold('five', 304, '5'); end $d$;
select is(concat_ws('; ', pg_temp.sends('five', '1'), pg_temp.credits('five', 'five note', '3'), pg_temp.out_of('five', 304) || ' out', pg_temp.ahead('five'), pg_temp.sends('five', '2')),
  'left 4; ok; 1 out; 3; ERR DKJ03 line:1', 'of 5 with one delivered 3 are credited: nobody brought anything');
do $d$ begin perform pg_temp.sold('back', 304, '5'); end $d$;
select is(concat_ws('; ', pg_temp.sends('back', '3'), pg_temp.returns('back', '1', false), pg_temp.credits('back', 'back note', '2'), pg_temp.out_of('back', 304) || ' out', pg_temp.ahead('back'), pg_temp.sends('back', '2')),
  'left 2; ok; ok; 2 out; 1; ERR DKJ03 line:1', 'one came back already: it is the first of the two credited, the other never left');
do $d$ begin perform pg_temp.sold('none', 304, '3'); end $d$;
select is(concat_ws('; ', pg_temp.credits('none', 'none note', '1'), pg_temp.out_of('none', 304) || ' out', pg_temp.sends('none', '3'), pg_temp.sends('none', '2')),
  'ok; 0 out; ERR DKJ03 line:2; left 0', 'credited before anything left: two can leave');

-- ── more than one credit note, and one that is cancelled ──
select is(concat_ws('; ', pg_temp.credits('five', 'five more', '2'), pg_temp.out_of('five', 304) || ' out', pg_temp.ahead('five'), pg_temp.sends('five', '1')),
  'ok; 0 out; 4; ERR DKJ03 line:0', 'the second credit note reaches the piece at the customer, which comes back');
select is(concat_ws('; ', pg_temp.cancels('five note'), pg_temp.out_of('five', 304) || ' out', pg_temp.ahead('five')),
  'ok; 0 out; 1', 'the first one cancelled: of the two that are credited one is back, and one never left');
select is(concat_ws('; ', pg_temp.sends('five', '4'), pg_temp.sends('five', '3')), 'ERR DKJ03 line:3; left 0', 'so three can leave');
select is(concat_ws('; ', pg_temp.credits('none', 'none kept', '1', '{"to": "customer"}'), pg_temp.ahead('none')), 'ok; 1', 'a credit note whose customer keeps the goods takes nothing off');

-- ── goods that go again ──
do $d$ begin perform pg_temp.sold('again', 304, '5'); end $d$;
select is(concat_ws('; ', pg_temp.sends('again', '3'), pg_temp.returns('again', '1', true), pg_temp.credits('again', 'again note', '2'), pg_temp.out_of('again', 304) || ' out', pg_temp.ahead('again'), pg_temp.sends('again', '2')),
  'left 2; ok; ok; 2 out; 1; ERR DKJ03 line:1', 'the piece that lies here to go again is credited first, then one that never left');
select is(concat_ws('; ', pg_temp.sends('again', '1'), pg_temp.credits('again', 'again all', '3'), pg_temp.out_of('again', 304) || ' out'), 'left 0; ok; 0 out', 'the rest credited brings back what is at the customer');

-- ── an item made of others, and pieces with a tag ──
do $d$ begin perform pg_temp.sold('plates', 305, '4'); end $d$;
select is(concat_ws('; ', pg_temp.sends('plates', '2'), pg_temp.credits('plates', 'plates note', '1'), pg_temp.out_of('plates', 302) || ' milk', pg_temp.out_of('plates', 303) || ' beans', pg_temp.ahead('plates'),
    pg_temp.credits('plates', 'plates more', '2'), pg_temp.out_of('plates', 302) || ' milk', pg_temp.out_of('plates', 303) || ' beans'),
  'left 2; ok; 0.44 milk; 4 beans; 1; ok; 0.22 milk; 2 beans', 'two plates of four are out: one credited takes nothing back, and two more bring one plate back with all its parts');
do $d$ begin perform pg_temp.sold('basket', 309, '2'); end $d$;
select is(concat_ws('; ', pg_temp.sends('basket', '1', '[{"tag": "E28068940000401561D6B001"}]'), pg_temp.credits('basket', 'basket note', '1'), pg_temp.out_of('basket', 309) || ' out', pg_temp.credits('basket', 'basket more', '1'),
    pg_temp.out_of('basket', 309) || ' out'), 'left 1; ok; 1 out; ok; 0 out', 'a piece with a tag stays with the customer until it is its turn, and comes back whole');

-- ── an order ──
do $d$
declare v text; o uuid;
begin
  v := pg_temp.run_as(pg_temp.u(1), format($s$select public.save_customer_order_draft_v1(%L, null, null, %L, %L, %L, '', 'Goods', %L::jsonb)::text$s$, pg_temp.u(101), pg_temp.u(203), pg_temp.today() - 3, pg_temp.today() - 1, pg_temp.goods(304, '6')));
  o := (v::jsonb ->> 'order_id')::uuid;
  perform pg_temp.run_as(pg_temp.u(1), format('select public.confirm_customer_order_v1(%L, %L, 1, 1)::text', pg_temp.u(101), o));
  insert into doc select 'order', null, lines -> 0 ->> 'line_id', o from public.customer_order_revisions where order_id = o limit 1;
  perform pg_temp.sends('order', '2', null, 'order');
  v := pg_temp.run_as(pg_temp.u(1), format('select public.prepare_order_invoice_v1(%L, %L, %L, %L)::text', pg_temp.u(101), o, pg_temp.today(), pg_temp.today() + 30));
  v := pg_temp.run_as(pg_temp.u(1), format('select public.invoice_customer_order_v1(%L, %L, %s, gen_random_uuid())::text', pg_temp.u(101), o, v::jsonb ->> 'draft_revision'));
  update doc set id = (v::jsonb ->> 'invoice_id')::uuid where k = 'order';
end $d$;
create function pg_temp.order_says() returns text language sql as $f$
  select concat_ws(' ', x ->> 'state', x #>> '{lines,0,ordered}', x #>> '{lines,0,delivered}', x #>> '{lines,0,left}', x #>> '{lines,0,credited}') || case when public.customer_order_late(o) then ', late' else '' end
    from public.customer_orders o cross join lateral public.customer_order_delivery(o) x where o.id = (select ord from doc where k = 'order')
$f$;
select is(concat_ws('; ', pg_temp.order_says(), pg_temp.credits('order', 'order note', '3'), pg_temp.order_says(), pg_temp.ahead('order', 'order'), pg_temp.sends('order', '2', null, 'order')),
  'partial 6 2 4 0, late; ok; partial 6 2 1 3, late; 3; ERR DKJ03 line:1', 'on the order too: 2 delivered, 3 credited, 1 left');
select is(concat_ws('; ', pg_temp.credits('order', 'order rest', '1'), pg_temp.order_says(), pg_temp.sends('order', '1', null, 'order')),
  'ok; complete 6 2 0 4; ERR DKJ03 line:0', 'the rest credited: nothing is left, two were delivered, and the order is not late');
select is(concat_ws('; ', pg_temp.cancels('order rest'), pg_temp.order_says(), pg_temp.sends('order', '1', null, 'order'), pg_temp.order_says()),
  'ok; partial 6 2 1 3, late; left 0; complete 6 3 0 3', 'that credit note cancelled: the last one can leave');

-- ── goods that left with their invoice ──
update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": false}' where id = pg_temp.u(101);
do $d$ begin perform pg_temp.sold('at once', 304, '5'); end $d$;
create function pg_temp.came_back(p_k text) returns text language sql as $f$
  select trim_scale(sum(r.quantity))::text from public.stock_reversals r join public.stock_movements m on m.id = r.source_movement_id where m.invoice_id = (select id from doc where k = p_k)
$f$;
select is(concat_ws('; ', pg_temp.credits('at once', 'at once note', '2'), pg_temp.came_back('at once') || ' back', pg_temp.credits('at once', 'at once more', '3'), pg_temp.came_back('at once') || ' back'),
  'ok; 2 back; ok; 5 back', 'goods that left with the invoice come back as they are credited');
select * from finish();
rollback;
