-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Selling an item made of others takes its components, all or none, at the till and for a confirmed charge. Rolled back.
begin;
select plan(39);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
-- the answer of a statement run as a person, the deferred checks included, or ERR, its code and its detail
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
-- what the ledger says is at the customer for an item: sold less brought back
create or replace function pg_temp.at_customer(p_item int) returns text language sql as $f$
  select trim_scale(coalesce(sum(quantity), 0))::text from public.stock_balances
   where item_id = pg_temp.u(p_item) and location_id = pg_temp.place('customer')
$f$;
-- a sale of one goods line, paid in cash: the receipt's id, or what refused it (p_more: what else the line says)
create or replace function pg_temp.sale(p_req int, p_item int, p_qty text, p_more text default '') returns text language plpgsql as $f$
declare v_draft text; v_out text;
begin
  v_draft := pg_temp.run_as(pg_temp.u(1), format('select public.counter_receipt_draft_v1(%L, %L, null, null, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req),
    format('{"source_ref": "k-%s", "lines": [{"item_id": "%s", "quantity": "%s", "supply": "goods"%s}]}', p_req, pg_temp.u(p_item), p_qty, p_more)));
  if v_draft not like '{%' then return 'draft ' || v_draft; end if;
  v_out := pg_temp.run_as(pg_temp.u(1), format('select public.counter_receipt_finalize_v1(%L, %L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req + 1),
    v_draft::jsonb ->> 'receipt_id', (v_draft::jsonb ->> 'revision')::int, format('[{"kind": "cash", "amount_minor": %s}]', v_draft::jsonb #>> '{totals,gross_minor}')));
  if v_out not like '{%' then return 'finalize ' || v_out; end if;
  return v_draft::jsonb ->> 'receipt_id';
end
$f$;
create or replace function pg_temp.rec(p_key text) returns uuid language sql stable as $f$
  select case when current_setting(p_key, true) ~ '^[0-9a-f-]{36}$' then current_setting(p_key, true)::uuid end
$f$;
-- the goods of a correction's line taken back: the answer, or the refusal's code and detail without its sentence
create or replace function pg_temp.take_back(p_req int, p_correction uuid, p_qty text) returns text language sql as $f$
  select split_part(pg_temp.run_as(pg_temp.u(1), format('select public.counter_goods_return_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req),
    p_correction, format('[{"corrects_line_id": "%s", "quantity": "%s"}]',
      (select id from public.counter_receipt_lines where receipt_id = p_correction and line_no = 1), p_qty))), ' (', 1)
$f$;
-- the counter's door: a correction crediting a quantity of the receipt's line, then the goods of it taken back (p_back:
-- the quantity taken back, when it is not the one credited); the correction is kept in r.correction
create or replace function pg_temp.credit_and_return(p_req int, p_receipt uuid, p_qty text, p_back text default null) returns text language plpgsql as $f$
declare v_corr text; v_ret text;
begin
  v_corr := pg_temp.run_as(pg_temp.u(1), format('select public.counter_receipt_correct_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req), p_receipt,
    format('{"lines": [{"corrects_line_id": "%s", "quantity": "%s"}]}',
      (select id from public.counter_receipt_lines where receipt_id = p_receipt and line_no = 1), p_qty)));
  if v_corr not like '{%' then return 'correction ' || split_part(v_corr, ' (', 1); end if;
  perform set_config('r.correction', v_corr::jsonb ->> 'receipt_id', false);
  v_ret := pg_temp.take_back(p_req + 1, (v_corr::jsonb ->> 'receipt_id')::uuid, coalesce(p_back, p_qty));
  if v_ret not like '{%' then return 'credited, return ' || v_ret; end if;
  return 'credited, returned ' || (v_ret::jsonb ->> 'movements');
end
$f$;
-- the stock door: a customer return of the receipt's sale movement (p_nth: which of them, in the order the sale made them)
create or replace function pg_temp.stock_back(p_req int, p_receipt uuid, p_qty text, p_nth int default 1) returns text language sql as $f$
  select left(pg_temp.run_as(pg_temp.u(1), format('select public.stock_return_v1(%L, %L, %L, ''customer'', %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req),
    pg_temp.u(p_req + 10000), jsonb_build_array(jsonb_build_object(
      'return_line_id', pg_temp.u(p_req + 20000),
      'source_movement_id', (select m.id from public.stock_movements m where m.counter_receipt_id = p_receipt and m.reason = 'sale' order by m.line_no, m.part offset p_nth - 1 limit 1),
      'quantity', p_qty, 'location', pg_temp.place('MAIN'))))), 9)
$f$;
-- what the read of what can still be reversed says of a receipt's sale movements, in the order the sale made them:
-- reversed/remaining/number of reversals, each
create or replace function pg_temp.reversible(p_receipt uuid) returns text language sql as $f$
  select string_agg(trim_scale((x.value ->> 'reversed')::numeric)::text || '/' || trim_scale((x.value ->> 'remaining')::numeric)::text
           || '/' || jsonb_array_length(x.value -> 'reversals'), ' ' order by m.line_no, m.part)
    from jsonb_array_elements(pg_temp.run_as(pg_temp.u(1), format('select public.stock_reversible_v1(%L, %L::uuid[])::text', pg_temp.u(101),
           (select array_agg(id) from public.stock_movements where counter_receipt_id = p_receipt and reason = 'sale')))::jsonb) x
    join public.stock_movements m on m.id = (x.value ->> 'movement_id')::uuid
$f$;
-- what MAIN holds of an item, lot by lot (`-` is stock in no lot)
create or replace function pg_temp.lots(p_item int) returns text language sql as $f$
  select coalesce(string_agg(coalesce(l.lot_code, '-') || ':' || trim_scale(b.quantity)::text, ',' order by l.lot_code nulls last), 'nothing')
    from public.stock_balances b left join public.stock_lots l on l.id = b.lot_id
   where b.item_id = pg_temp.u(p_item) and b.location_id = pg_temp.place('MAIN') and b.quantity <> 0
$f$;
create or replace function pg_temp.stock_value() returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select trim_scale((public.stock_value_at_v1(%L, null) ->> ''total_minor'')::numeric)::text', pg_temp.u(101)))
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'composed-909@deskilo.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Composed goods', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "stockManagement": true, "stockLots": true, "stockReturns": true, "stockTakeOut": true, "stockRecipes": true, "stockCounts": true, "stockTags": true, "purchases": true, "purchaseOrders": true, "stockReceiving": true, "stockCycleCounts": true}', '{"member": ["manageStock"]}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key) values (pg_temp.u(801), pg_temp.u(101), 'Standard', 20, 'S', true, 'standard');
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'counter.fiscal_obligation', '"none"'::jsonb);
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(301), pg_temp.u(101), 'Dish', 900, true, 'piece', 'none', true),
  (pg_temp.u(302), pg_temp.u(101), 'Milk', 100, true, 'kg', 'none', true),
  (pg_temp.u(303), pg_temp.u(101), 'Bean', 100, true, 'piece', 'lot', true),
  (pg_temp.u(304), pg_temp.u(101), 'Cup', 400, true, 'piece', 'none', true),
  (pg_temp.u(305), pg_temp.u(101), 'Glass of wine', 500, true, 'piece', 'none', true),
  (pg_temp.u(306), pg_temp.u(101), 'Bottle', 1500, true, 'piece', 'none', true),
  (pg_temp.u(307), pg_temp.u(101), 'Menu', 1500, true, 'piece', 'none', true),
  (pg_temp.u(308), pg_temp.u(101), 'Mug', 500, true, 'piece', 'none', true);
insert into public.item_units (workspace_id, item_id, unit, factor_num, factor_den) values (pg_temp.u(101), pg_temp.u(306), 'glass', 1, 3);
-- revision p_rev of what an item, or its variant, is made of, valid from a day: p_parts holds item, quantity, unit and waste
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
-- what MAIN holds of the components: milk, beans lot by lot, cups, bottles
create or replace function pg_temp.shelf() returns text language sql as $f$
  select concat_ws(' ', pg_temp.on_hand(302), pg_temp.lots(303), pg_temp.on_hand(304), pg_temp.on_hand(306))
$f$;
select is(concat_ws(' ', left(pg_temp.receive(901, 302, '10'), 1), left(pg_temp.receive(902, 303, '10', 'F2', public.workspace_today(pg_temp.u(101)) + 60), 1),
    left(pg_temp.receive(903, 303, '3', 'F1', public.workspace_today(pg_temp.u(101)) + 30), 1), left(pg_temp.receive(904, 304, '10'), 1), left(pg_temp.receive(905, 306, '2'), 1),
    left(pg_temp.receive(906, 308, '5'), 1), pg_temp.shelf()),
  '{ { { { { { 10 F1:3,F2:10 10 2', 'fixture: milk, two lots of beans, cups and bottles are received');
select pg_temp.made_of(701, 301, 1, public.workspace_today(pg_temp.u(101)) - 20, '[[302, 0.2, "kg", 10], [303, 2, "piece", 0]]');
select pg_temp.made_of(702, 305, 1, public.workspace_today(pg_temp.u(101)) - 20, '[[306, 1, "glass", 0]]');


-- the charge of a quantity to a member, confirmed: ok, or the code, reason and component of the refusal
create or replace function pg_temp.charge(p_item int, p_qty int) returns text language plpgsql as $f$
declare h text;
begin
  perform pg_temp.run_as(pg_temp.u(1), format('select public.record_service_charge(%L, %L, %L, %s)::text', pg_temp.u(101), pg_temp.u(201), pg_temp.u(p_item), p_qty));
  update public.events set status = 'confirmed' where workspace_id = pg_temp.u(101) and type = 'service_charge' and status <> 'confirmed';
  return 'ok';
exception when others then
  get stacked diagnostics h = pg_exception_hint;
  return concat_ws(' ', sqlstate, nullif(h, ''));
end
$f$;
-- the code and the hint of planning a line of the till
create or replace function pg_temp.short_of(p_item int, p_qty text) returns text language plpgsql as $f$
declare h text;
begin
  perform public.counter_line_parts(pg_temp.u(101), pg_temp.u(p_item), null, pg_temp.place('MAIN'), p_qty, 'piece', '{}', '{}', false);
  return 'ok';
exception when others then
  get stacked diagnostics h = pg_exception_hint;
  return concat_ws(' ', sqlstate, h);
end
$f$;
do $d$ begin perform set_config('r.a', pg_temp.sale(1001, 301, '5'), false); end $d$;
select is(pg_temp.shelf(), '8.9 F2:3 10 2', 'five dishes take 1.1 kg of milk and ten beans, the first to expire first: ' || current_setting('r.a'));
select is((select count(*) from public.stock_movements where composition_id = pg_temp.u(701) and reason = 'sale'), 3::bigint, 'each movement names the composition it came from');
select is(pg_temp.sale(1001, 301, '5') || ' ' || pg_temp.shelf(), current_setting('r.a') || ' 8.9 F2:3 10 2', 'the same request twice sells once');
select matches(pg_temp.sale(1011, 301, '2'), '^finalize ERR DKG03', 'four beans are asked and three are there');
select is(pg_temp.shelf(), '8.9 F2:3 10 2', 'and the milk that was there did not move either');
select is(pg_temp.short_of(301, '2'), 'DKG03 Bean', 'the refusal names the component');
select is(pg_temp.charge(301, 2) || ' ' || pg_temp.shelf(), 'DKG03 Bean 8.9 F2:3 10 2', 'a charge is refused the same way, and names it');
update public.events set status = 'rejected' where workspace_id = pg_temp.u(101) and type = 'service_charge' and status <> 'confirmed';
select is(pg_temp.charge(301, 1) || ' ' || pg_temp.shelf(), 'ok 8.68 F2:1 10 2', 'a confirmed charge takes the components');
select is(left(pg_temp.receive(911, 303, '9', 'F3', public.workspace_today(pg_temp.u(101)) + 90), 1), '{', 'nine more beans are received');
select pg_temp.made_of(705, 307, 1, public.workspace_today(pg_temp.u(101)) - 20, '[[301, 1, "piece", 0], [304, 1, "piece", 0]]');
do $d$ begin perform set_config('r.m', pg_temp.sale(1021, 307, '1'), false); end $d$;
select is(pg_temp.shelf(), '8.46 F3:8 9 2', 'a menu of a dish and a cup takes the goods of both levels: ' || current_setting('r.m'));
do $d$ begin perform pg_temp.sale(1031, 305, '1'); perform pg_temp.sale(1041, 305, '1'); perform pg_temp.sale(1051, 305, '1'); end $d$;
select is(pg_temp.on_hand(306), '1.000001', 'a third of a bottle three times');
select pg_temp.made_of(703, 301, 2, public.workspace_today(pg_temp.u(101)), '[[304, 1, "piece", 0]]');
do $d$ begin
  perform set_config('deskilo.counter_offline_sync', 'on', true);
  perform set_config('deskilo.counter_offline_day', (public.workspace_today(pg_temp.u(101)) - 3)::text, true);
  perform set_config('r.o', pg_temp.sale(1061, 301, '1'), false);
  perform set_config('deskilo.counter_offline_sync', 'off', true);
end $d$;
select is(pg_temp.shelf(), '8.24 F3:6 9 1.000001', 'a sale made offline three days ago takes what the dish was made of then: ' || current_setting('r.o'));
do $d$ begin perform set_config('r.n', pg_temp.sale(1071, 301, '1'), false); end $d$;
select is(pg_temp.shelf(), '8.24 F3:6 8 1.000001', 'and one of today the cup it is made of now: ' || current_setting('r.n'));
select matches(pg_temp.receive(921, 301, '1'), '^ERR DKG11 .*composition_not_stocked', 'a composed item is not received');
select matches(pg_temp.run_as(pg_temp.u(1), format('select public.stock_count_record_v1(%L, %L, %L, %L::jsonb, ''1'', '''')::text', pg_temp.u(101), pg_temp.u(931), pg_temp.u(932),
    jsonb_build_object('item_id', pg_temp.u(301), 'location_id', pg_temp.place('MAIN')))), '^ERR DKG11 .*composition_not_stocked', 'nor counted');
select matches(pg_temp.run_as(pg_temp.u(1), format('select public.stock_move_v1(%L, %L, %L::jsonb, ''receipt'')::text', pg_temp.u(101), pg_temp.u(941),
    jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(304), 'quantity', '1', 'from', pg_temp.place('supplier'), 'to', pg_temp.place('MAIN'),
      'composition_id', pg_temp.u(701))))), '^ERR DKG11 .*malformed', 'no other door names a composition');
do $d$ begin perform set_config('r.p', pg_temp.sale(1081, 304, '2'), false); end $d$;
select is((select string_agg(m.quantity || ' ' || m.entered_unit || ' ' || m.part || ' ' || coalesce(m.composition_id::text, 'none'), ',')
             from public.stock_movements m where m.counter_receipt_id = pg_temp.rec('r.p')), '2.000000 piece 1 none', 'an ordinary item moves as itself');

-- an item composed only since today, sold offline three days ago: it was a plain item then, and moves as one
do $d$ begin
  perform pg_temp.made_of(704, 308, 1, public.workspace_today(pg_temp.u(101)), '[[304, 1, "piece", 0]]');
  perform set_config('r.cups', pg_temp.on_hand(304), false);
  perform set_config('deskilo.counter_offline_sync', 'on', true);
  perform set_config('deskilo.counter_offline_day', (public.workspace_today(pg_temp.u(101)) - 3)::text, true);
  perform set_config('r.q', pg_temp.sale(1091, 308, '2'), false);
  perform set_config('r.q9', pg_temp.sale(1101, 308, '9'), false);
  perform set_config('deskilo.counter_offline_sync', 'off', true);
end $d$;
select is((select string_agg(trim_scale(m.quantity) || ' ' || (m.item_id = pg_temp.u(308)) || ' ' || coalesce(m.composition_id::text, 'none'), ',')
             from public.stock_movements m where m.counter_receipt_id = pg_temp.rec('r.q')), '2 true none',
  'a sale of a day before the first composition moves the item itself: ' || current_setting('r.q'));
select matches(current_setting('r.q9'), '^finalize ERR DKG03', 'and more of it than there is, is refused as for any plain item');
select is(pg_temp.on_hand(308) || ' ' || (pg_temp.on_hand(304) = current_setting('r.cups')), '3 true', 'the two are gone, the nine not, and no cup');

-- a component tracked piece by piece: the sale names none, so it is refused and names the component
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable, tag_mode) values
  (pg_temp.u(309), pg_temp.u(101), 'Basket', 4000, true, 'piece', 'serial', true, 'per_unit');
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(310), pg_temp.u(101), 'Hamper', 6000, true, 'piece', 'none', true);
select pg_temp.made_of(706, 310, 1, public.workspace_today(pg_temp.u(101)) - 20, '[[304, 1, "piece", 0], [309, 1, "piece", 0]]');
select is(left(pg_temp.run_as(pg_temp.u(1), format('select public.stock_move_v1(%L, %L, %L::jsonb, ''receipt'')::text', pg_temp.u(101), pg_temp.u(951),
    jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(309), 'quantity', '2', 'from', pg_temp.place('supplier'), 'to', pg_temp.place('MAIN'),
      'new_lot', jsonb_build_object('code', 'B1', 'total_cost_minor', 1000), 'units', '[{"tag": "E28068940000401561D6B001"}, {"tag": "E28068940000401561D6B002"}]'::jsonb)))), 1), '{',
  'fixture: two baskets are received by their tags');
select is(split_part(pg_temp.sale(1111, 310, '1'), ' ', 3) || ' ' || current_setting('r.hint') || ' ' || pg_temp.on_hand(309) || ' ' || (pg_temp.on_hand(304) = current_setting('r.cups')),
  'DKG25 Basket 2 true', 'the till refuses a hamper whose basket is not named, by the name of the basket; nothing moves');
select is(pg_temp.charge(310, 1) || ' ' || pg_temp.on_hand(309) || ' ' || (pg_temp.on_hand(304) = current_setting('r.cups')),
  'DKG25 Basket 2 true', 'so does a confirmed charge');

-- an item made of others is stocked through no door
select matches(pg_temp.run_as(pg_temp.u(1), format('select public.stock_transfer_v1(%L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(961),
    jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(301), 'quantity', '1', 'from', pg_temp.place('MAIN'), 'to', pg_temp.place('LOSS'))))), '^ERR DKG11 .*composition_not_stocked', 'nor transferred');
select matches(pg_temp.run_as(pg_temp.u(1), format('select public.stock_consume_v1(%L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(962),
    jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(301), 'quantity', '1', 'from', pg_temp.place('MAIN'), 'to', pg_temp.place('LOSS'))))), '^ERR DKG11 .*composition_not_stocked', 'nor taken out');
select matches(pg_temp.run_as(pg_temp.u(1), format('select public.stock_move_v1(%L, %L, %L::jsonb, ''opening'')::text', pg_temp.u(101), pg_temp.u(963),
    jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(301), 'quantity', '1', 'from', pg_temp.place('opening'), 'to', pg_temp.place('MAIN'))))), '^ERR DKG11 .*composition_not_stocked', 'nor opened with a stock');
select matches(pg_temp.run_as(pg_temp.u(1), format('select public.stock_count_plan_save_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(964), pg_temp.u(965),
    jsonb_build_object('name', 'Dishes', 'scope_kind', 'items', 'item_ids', jsonb_build_array(pg_temp.u(301)), 'interval_days', 7, 'next_due_on', public.workspace_today(pg_temp.u(101))))),
  '^ERR DKG11 .*composition_not_stocked', 'nor planned to be counted');
insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u(401), pg_temp.u(101), 'S-1', 'Kitchen Co');
insert into public.purchase_orders (id, workspace_id, year, number, supplier_id, state, currency, created_by_member_id) values
  (pg_temp.u(501), pg_temp.u(101), 2026, 1, pg_temp.u(401), 'draft', 'EUR', pg_temp.u(201));
insert into public.purchase_order_lines (workspace_id, order_id, line_no, service_id, description, quantity, unit, unit_price_cents) values
  (pg_temp.u(101), pg_temp.u(501), 1, pg_temp.u(301), '', 2, 'piece', 1200);
update public.purchase_orders set state = 'sent', sent_at = now(), sent_via = 'print' where id = pg_temp.u(501);
select matches(pg_temp.run_as(pg_temp.u(1), format('select public.record_receipt_and_put_away_v1(%L, %L, %s, %L, %L::jsonb, ''dock'', %L, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(501), (select revision from public.purchase_orders where id = pg_temp.u(501)), public.workspace_today(pg_temp.u(101)), '[{"line_no": 1, "quantity": 1}]', pg_temp.u(966),
    jsonb_build_array(jsonb_build_object('line_no', 1, 'quantity', 1, 'location_id', pg_temp.place('MAIN'))))), '^ERR DKG11 .*composition_not_stocked', 'nor put away from a purchase');

-- a component's lot past its date is not taken, though it is the first to expire
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(311), pg_temp.u(101), 'Cream', 100, true, 'piece', 'lot', true), (pg_temp.u(312), pg_temp.u(101), 'Cake', 700, true, 'piece', 'none', true);
select pg_temp.made_of(709, 312, 1, public.workspace_today(pg_temp.u(101)) - 20, '[[311, 1, "piece", 0]]');
select is(left(pg_temp.receive(971, 311, '4', 'C1', public.workspace_today(pg_temp.u(101)) + 1), 1) || left(pg_temp.receive(972, 311, '2', 'C2', public.workspace_today(pg_temp.u(101)) + 9), 1), '{{', 'fixture: two lots of cream');
update public.stock_lots set expires_on = public.workspace_today(pg_temp.u(101)) - 1 where workspace_id = pg_temp.u(101) and lot_code = 'C1';
do $d$ begin perform set_config('r.k', pg_temp.sale(1121, 312, '1'), false); end $d$;
select is(pg_temp.lots(311), 'C1:4,C2:1', 'the cake takes cream that is fit to sell: ' || current_setting('r.k'));
select matches(pg_temp.sale(1131, 312, '2'), '^finalize ERR DKG03 .*"expired"', 'and is refused when only expired cream is left');
select is(pg_temp.charge(312, 2) || ' ' || pg_temp.lots(311), 'DKG15 Cream C1:4,C2:1', 'so is a charge, by the name of the cream');
update public.events set status = 'rejected' where workspace_id = pg_temp.u(101) and type = 'service_charge' and status <> 'confirmed';

-- what the readers say of an item made of others
create or replace function pg_temp.key_of(p_item int) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select coalesce((select trim_scale((x ->> ''quantity'')::numeric)::text from jsonb_array_elements(public.counter_till_stock_v1(%L, null)) x where x ->> ''item_id'' = %L), ''nothing'')',
    pg_temp.u(101), pg_temp.u(p_item)))
$f$;
update public.workspaces set feature_flags = feature_flags || '{"counterStockOnKeys": true, "counterTillSessions": true}' where id = pg_temp.u(101);
update public.services set till_shows_stock = true where id in (pg_temp.u(301), pg_temp.u(304));
select is(pg_temp.key_of(301) || ' ' || pg_temp.key_of(304), pg_temp.on_hand(304) || ' ' || pg_temp.on_hand(304),
  'the key of the till says how many dishes, a cup each, can be made, and how many cups there are');
update public.workspaces set feature_flags = feature_flags - 'counterStockOnKeys' - 'counterTillSessions' where id = pg_temp.u(101);
insert into public.stock_reorder_points (workspace_id, company_id, item_id, site_id, reorder_point, active)
select w.id, w.company_id, pg_temp.u(i), public.stock_site_of(pg_temp.place('MAIN')), 500, true
  from public.workspaces w cross join unnest(array[304, 312]) i where w.id = pg_temp.u(101);
select is((select string_agg(r.item_name, ',') from public.stock_low_rows(pg_temp.u(101), null) r), 'Cup', 'a cake is never low in stock, a cup is');

-- the count on the item's own record: gone with its composition, and it stays gone when it is sold
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values (pg_temp.u(313), pg_temp.u(101), 'Tray', 700, true, 'piece', 'none', true);
do $d$ begin perform pg_temp.receive(981, 313, '1'); perform pg_temp.sale(1141, 313, '1'); end $d$;
select is((select stock from public.services where id = pg_temp.u(313)), 0, 'a tray sold out counts none');
do $d$ begin
  perform set_config('r.t', pg_temp.run_as(pg_temp.u(1), format('select public.save_item_composition_v1(%L, %L, null, 0, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(313), pg_temp.u(982),
    jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(304), 'quantity', '1', 'unit', 'piece', 'waste_percent', '0')))), false);
end $d$;
select is((select coalesce(stock::text, 'none') from public.services where id = pg_temp.u(313)), 'none', 'made of a cup it has no count of its own: ' || current_setting('r.t'));
do $d$ begin perform set_config('r.t', pg_temp.sale(1161, 313, '1'), false); end $d$;
select is((select coalesce(stock::text, 'none') from public.services where id = pg_temp.u(313)), 'none', 'nor when it is sold: ' || current_setting('r.t'));

-- the switch of the compositions hides their editor: what is composed still sells its components
update public.workspaces set feature_flags = feature_flags || '{"stockRecipes": false}' where id = pg_temp.u(101);
do $d$ begin perform set_config('r.w', pg_temp.sale(1151, 312, '1'), false); end $d$;
select is(pg_temp.lots(311), 'C1:4', 'with the function switched off a cake still takes its cream: ' || current_setting('r.w'));

select * from finish();
rollback;
