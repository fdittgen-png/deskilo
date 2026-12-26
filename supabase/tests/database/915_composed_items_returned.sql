-- SPDX-License-Identifier: AGPL-3.0-or-later
-- An item made of others comes back as what was sold: the components of the sale, never those of today, and part returns
-- together equal the sale. Rolled back.
begin;
select plan(16);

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
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'composed-915@deskilo.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Composed goods', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "stockManagement": true, "stockLots": true, "stockReturns": true, "stockTakeOut": true, "stockRecipes": true, "stockCounts": true, "stockTags": true}', '{"member": ["manageStock"]}');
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


do $d$ begin perform set_config('r.a', pg_temp.sale(1001, 301, '5'), false); end $d$;
select is(pg_temp.shelf(), '8.9 F2:3 10 2', 'five dishes take their milk with the waste, and the beans first to expire first: ' || current_setting('r.a'));
select pg_temp.made_of(703, 301, 2, public.workspace_today(pg_temp.u(101)), '[[304, 1, "piece", 0]]');
select is(pg_temp.credit_and_return(1011, pg_temp.rec('r.a'), '2') || '|' || pg_temp.shelf(), 'credited, returned 3|9.34 F1:3,F2:4 10 2',
  'the dish is made of a cup by now: two of the dishes sold bring back milk and beans, by the same share');
select is(pg_temp.credit_and_return(1021, pg_temp.rec('r.a'), '3') || '|' || pg_temp.shelf(), 'credited, returned 2|10 F1:3,F2:10 10 2',
  'the rest brings back all that is still out, and no cup');
do $d$ begin perform set_config('r.b', pg_temp.sale(1101, 305, '3'), false); end $d$;
select is(pg_temp.on_hand(306), '1', 'three glasses are one bottle');
select is(pg_temp.credit_and_return(1111, pg_temp.rec('r.b'), '1') || ' ' || pg_temp.credit_and_return(1121, pg_temp.rec('r.b'), '1') || ' '
    || pg_temp.credit_and_return(1131, pg_temp.rec('r.b'), '1') || ' ' || pg_temp.on_hand(306),
  'credited, returned 1 credited, returned 1 credited, returned 1 2', 'taken back in three parts, the bottle is whole again');
select is((select sum(r.quantity) - 1 from public.stock_reversals r join public.stock_movements m on m.id = r.source_movement_id
            where m.counter_receipt_id = pg_temp.rec('r.b')), 0::numeric, 'and the three returns together are the sale');
do $d$ begin perform set_config('r.c', pg_temp.sale(1201, 308, '2'), false); end $d$;
select pg_temp.made_of(704, 308, 1, public.workspace_today(pg_temp.u(101)), '[[304, 1, "piece", 0]]');
select is(pg_temp.credit_and_return(1211, pg_temp.rec('r.c'), '2') || '|' || pg_temp.on_hand(308) || ' ' || pg_temp.on_hand(304), 'credited, returned 1|5 10',
  'what was sold before it was composed comes back as itself');
select is(split_part(pg_temp.take_back(1301, pg_temp.rec('r.correction'), '1'), ' ', 2), 'DKL08', 'more than the correction credits is refused');

-- part of a component came back by the stock door: what is still left of the line is told, and can be taken back
select is(left(pg_temp.receive(907, 302, '10'), 1), '{', 'more milk is received');
do $d$ begin
  perform pg_temp.made_of(708, 307, 1, public.workspace_today(pg_temp.u(101)) - 20, '[[302, 0.3, "kg", 0], [304, 1, "piece", 0]]');
  perform set_config('r.d', pg_temp.sale(1401, 307, '3'), false);
end $d$;
-- 0.9 kg of milk and three cups are out; half a kilo of the milk comes back by the stock door
select is(pg_temp.stock_back(1411, pg_temp.rec('r.d'), '0.5', 1), '{"kind": ', 'half a kilo of its milk comes back by the stock door');
select is(pg_temp.credit_and_return(1421, pg_temp.rec('r.d'), '2'), 'credited, return ERR DKL08 {"left": "1.333333", "line": 1, "reason": "already_back"}',
  'two menus need more milk than is out: what is left of the line is told');
select is(pg_temp.take_back(1431, pg_temp.rec('r.correction'), '1.333333') like '{%', true, 'and exactly that much is taken back');
select is(pg_temp.on_hand(302) || ' ' || pg_temp.on_hand(304), '20 8.333333', 'all the milk is back but what no six decimals hold, and the cups by the same share');

-- a variant made of other things than its item
insert into public.item_variants (id, workspace_id, item_id, canonical) values (pg_temp.u(601), pg_temp.u(101), pg_temp.u(307), 'size:l');
do $d$ begin
  perform pg_temp.made_of(709, 307, 1, public.workspace_today(pg_temp.u(101)) - 20, '[[306, 1, "piece", 0]]', 601);
  perform set_config('r.before', pg_temp.shelf(), false);
  perform set_config('r.v', pg_temp.sale(1501, 307, '1', format(', "variant_id": "%s"', pg_temp.u(601))), false);
end $d$;
select is((select string_agg((m.item_id = pg_temp.u(306)) || ' ' || trim_scale(m.quantity), ',') from public.stock_movements m where m.counter_receipt_id = pg_temp.rec('r.v')
             and m.composition_id = pg_temp.u(709)) || ' ' || pg_temp.on_hand(306), 'true 1 1', 'the large menu takes the bottle of its own composition: ' || current_setting('r.v'));
select is(pg_temp.credit_and_return(1511, pg_temp.rec('r.v'), '1') || ' ' || (pg_temp.shelf() = current_setting('r.before')), 'credited, returned 1 true', 'and brings back that bottle, nothing else');

select * from finish();
rollback;
