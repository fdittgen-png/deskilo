-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Cancelling an invoice says where its goods are. Ten of each item are bought; after every step what is on the shelf and what is
-- with the customer are together those ten (pg_temp.sum), no goods are taken twice, and what the customer keeps is listed
-- until it is received back or invoiced again. The old form of the call goes on to work. Rolled back.
begin;
select plan(21);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.today() returns date language sql stable security definer as $f$
  select public.workspace_today(pg_temp.u(101))
$f$;
-- the answer of a statement run as a user, the deferred checks included, or ERR, its code and its detail
create or replace function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
    set constraints all immediate;
    set constraints all deferred;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '') || ' (' || sqlerrm || ')';
  end;
  execute 'reset role';
  return coalesce(v, 'null');
end $f$;
create or replace function pg_temp.loc(p_code text) returns uuid language sql stable as $f$
  select id from public.stock_locations where workspace_id = pg_temp.u(101) and code = p_code
$f$;
create or replace function pg_temp.place(p_kind text) returns uuid language sql stable as $f$
  select id from public.stock_locations where workspace_id = pg_temp.u(101) and kind = p_kind order by created_datetime limit 1
$f$;
-- The reads are volatile on purpose: they must see what a command run earlier in the same statement wrote.
create or replace function pg_temp.on_hand(p_item int) returns text language sql as $f$
  select trim_scale(coalesce(sum(quantity), 0))::text from public.stock_balances
   where item_id = pg_temp.u(p_item) and location_id = pg_temp.loc('MAIN')
$f$;
-- what the ledger says is still at the customer for an invoice: out to the customer less back from the customer
create or replace function pg_temp.still_out(p_invoice uuid) returns text language sql as $f$
  select trim_scale(coalesce(sum(case when m.to_location_id = pg_temp.place('customer') then m.quantity else 0 end)
                           - sum(case when m.from_location_id = pg_temp.place('customer') then m.quantity else 0 end), 0))::text
    from public.stock_movements m where m.workspace_id = pg_temp.u(101) and m.invoice_id = p_invoice
$f$;
-- the invoices whose goods at the customer are not what the invoice says (in the item's inventory unit): its quantity
-- while it stands, nothing once voided
create or replace function pg_temp.disagreeing() returns text language sql as $f$
  select coalesce(string_agg(x.item || ' sold ' || trim_scale(x.sold)::text || case when x.voided then ' (voided)' else '' end
                             || ', at the customer ' || trim_scale(x.out_now)::text, '; ' order by x.item), '')
    from (select s.name as item, i.voided_at is not null as voided,
                 (select sum(public.stock_to_inventory((l #>> '{stock,item_id}')::uuid, l #>> '{commercial,unit,code}', (l #>> '{commercial,quantity}')::numeric))
                    from jsonb_array_elements(i.lines) l where l ->> 'supply' = 'goods') as sold,
                 pg_temp.still_out(i.id)::numeric as out_now
            from public.invoices i
            join public.services s on s.id = (select (l #>> '{stock,item_id}')::uuid from jsonb_array_elements(i.lines) l where l ->> 'supply' = 'goods' limit 1)
           where i.workspace_id = pg_temp.u(101)) x
   where x.out_now < 0 or x.out_now > x.sold or (x.voided and x.out_now <> 0)
$f$;
create or replace function pg_temp.goods(p_item int, p_qty text, p_unit text default 'piece', p_units jsonb default null) returns jsonb language sql as $f$
  select jsonb_strip_nulls(jsonb_build_object('description', 'Goods', 'quantity', p_qty, 'unit_price', '10', 'basis', 'net',
    'supply', 'goods', 'item_id', pg_temp.u(p_item), 'unit', jsonb_build_object('code', p_unit, 'label', p_unit, 'un_ece_code', 'C62'),
    'units', p_units))
$f$;
-- an invoice of one goods line, issued: its id, or what refused it
create or replace function pg_temp.invoice(p_req int, p_item int, p_qty text, p_unit text default 'piece', p_units jsonb default null) returns text language plpgsql as $f$
declare v_draft text; v_out text;
begin
  v_draft := pg_temp.run_as(1, format($q$select public.save_standalone_invoice_draft_v1(%L, null, null, %L, %L, %L, '', '', %L)::text$q$,
    pg_temp.u(101), pg_temp.u(203), pg_temp.today(), pg_temp.today() + 30, jsonb_build_array(pg_temp.goods(p_item, p_qty, p_unit, p_units))));
  if v_draft not like '{%' then return 'draft ' || v_draft; end if;
  v_out := pg_temp.run_as(1, format('select public.issue_standalone_invoice_v1(%L, %L, 1, %L)::text', pg_temp.u(101), v_draft::jsonb ->> 'draft_id', pg_temp.u(p_req)));
  if v_out not like '{%' then return 'issue ' || v_out; end if;
  return v_out::jsonb ->> 'invoice_id';
end $f$;
create or replace function pg_temp.inv(p_key text) returns uuid language sql stable as $f$
  select case when current_setting(p_key, true) ~ '^[0-9a-f-]{36}$' then current_setting(p_key, true)::uuid end
$f$;
-- a return of an invoice's first sale movement, by the stock door: `customer` (back to MAIN) or `correction`
create or replace function pg_temp.back(p_req int, p_kind text, p_invoice uuid, p_qty text, p_units jsonb default null) returns text language sql as $f$
  select left(pg_temp.run_as(1, format('select public.stock_return_v1(%L, %L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req),
    pg_temp.u(p_req + 10000), p_kind, jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
      'return_line_id', pg_temp.u(p_req + 20000),
      'source_movement_id', (select m.id from public.stock_movements m where m.invoice_id = p_invoice and m.reason = 'sale' order by m.line_no, m.part limit 1),
      'quantity', p_qty, 'location', case when p_kind = 'customer' then pg_temp.loc('MAIN') end, 'units', p_units))))), 9)
$f$;
create or replace function pg_temp.void(p_invoice uuid) returns text language sql as $f$
  select pg_temp.run_as(1, format('select public.void_invoice(%L)::text', p_invoice))
$f$;
create or replace function pg_temp.stock_value() returns text language sql as $f$
  select pg_temp.run_as(1, format('select trim_scale((public.stock_value_at_v1(%L, null) ->> ''total_minor'')::numeric)::text', pg_temp.u(101)))
$f$;
-- the cost frozen on what an invoice sold, less what came back for it
create or replace function pg_temp.cost_of(p_invoice uuid) returns text language sql as $f$
  select trim_scale(round(coalesce(sum(case when m.to_location_id = pg_temp.place('customer') then m.quantity * m.unit_cost
                                            else -m.quantity * m.unit_cost end), 0)))::text
    from public.stock_movements m where m.workspace_id = pg_temp.u(101) and m.invoice_id = p_invoice
$f$;
-- what MAIN holds of an item, lot by lot
create or replace function pg_temp.lots(p_item int) returns text language sql as $f$
  select string_agg(l.lot_code || ':' || trim_scale(b.quantity)::text, ',' order by l.lot_code)
    from public.stock_balances b join public.stock_lots l on l.id = b.lot_id
   where b.item_id = pg_temp.u(p_item) and b.location_id = pg_temp.loc('MAIN')
$f$;
-- the pieces of an item that are at MAIN, and those at the customer
create or replace function pg_temp.pieces(p_item int) returns text language sql as $f$
  select count(*) filter (where location_id = pg_temp.loc('MAIN')) || ' at MAIN, '
         || count(*) filter (where location_id = pg_temp.place('customer')) || ' at the customer'
    from public.stock_tagged_units where workspace_id = pg_temp.u(101) and item_id = pg_temp.u(p_item)
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'once' || n || '@example.test', '', now(), now(), now() from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Cancelled goods', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "services": true, "stockManagement": true, "stockLots": true, "stockTags": true, "stockReturns": true}',
        '{"admin": ["manageStock"]}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01');
update public.profiles set display_name = 'Ana Martin', company = 'Martin SAS', street = '1 rue X',
       postal_code = '75001', city = 'Paris', country_code = 'FR', legal_id = '12345678900012'
 where id = pg_temp.u(3);
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01');
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable, tag_mode, vat_rate_id) values
  (pg_temp.u(401), pg_temp.u(101), 'Mugs', 1000, true, 'piece', 'none', true, 'none', null),
  (pg_temp.u(402), pg_temp.u(101), 'Cups', 1000, true, 'piece', 'none', true, 'none', null),
  (pg_temp.u(403), pg_temp.u(101), 'Plates', 1000, true, 'piece', 'none', true, 'none', null),
  (pg_temp.u(404), pg_temp.u(101), 'Honey', 800, true, 'piece', 'expiry', true, 'none', null),
  (pg_temp.u(405), pg_temp.u(101), 'Glasses', 1000, true, 'piece', 'none', true, 'none', null),
  (pg_temp.u(406), pg_temp.u(101), 'Baskets', 4000, true, 'piece', 'serial', true, 'per_unit', null);
insert into public.item_units (workspace_id, item_id, unit, factor_num, factor_den) values (pg_temp.u(101), pg_temp.u(405), 'box', 6, 1);

-- ── the stock: ten of each, the honey in two lots at 3.00 a jar ──
select ok(pg_temp.run_as(1, format('select public.stock_move_v1(%L, %L, %L::jsonb, ''receipt'')::text', pg_temp.u(101), pg_temp.u(901), jsonb_build_array(
  jsonb_build_object('item_id', pg_temp.u(401), 'quantity', '10', 'from', pg_temp.place('supplier'), 'to', pg_temp.loc('MAIN')),
  jsonb_build_object('item_id', pg_temp.u(402), 'quantity', '10', 'from', pg_temp.place('supplier'), 'to', pg_temp.loc('MAIN')),
  jsonb_build_object('item_id', pg_temp.u(403), 'quantity', '10', 'from', pg_temp.place('supplier'), 'to', pg_temp.loc('MAIN')),
  jsonb_build_object('item_id', pg_temp.u(405), 'quantity', '10', 'from', pg_temp.place('supplier'), 'to', pg_temp.loc('MAIN')),
  jsonb_build_object('item_id', pg_temp.u(404), 'quantity', '5', 'from', pg_temp.place('supplier'), 'to', pg_temp.loc('MAIN'),
                     'new_lot', jsonb_build_object('code', 'LATE', 'expires_on', pg_temp.today() + 90, 'total_cost_minor', 1500)),
  jsonb_build_object('item_id', pg_temp.u(404), 'quantity', '5', 'from', pg_temp.place('supplier'), 'to', pg_temp.loc('MAIN'),
                     'new_lot', jsonb_build_object('code', 'EARLY', 'expires_on', pg_temp.today() + 10, 'total_cost_minor', 1500)),
  jsonb_build_object('item_id', pg_temp.u(406), 'quantity', '3', 'from', pg_temp.place('supplier'), 'to', pg_temp.loc('MAIN'),
                     'units', jsonb_build_array(jsonb_build_object('tag', 'E28068940000401561D6A001'), jsonb_build_object('tag', 'E28068940000401561D6A002'),
                                                jsonb_build_object('tag', 'E28068940000401561D6A003')),
                     'new_lot', jsonb_build_object('code', 'BASKETS', 'total_cost_minor', 9000))))) like '{%',
  'fixture: the goods are received at MAIN');


-- the shelf, the customer, and whether they are together what was bought
create or replace function pg_temp.sum(p_item int, p_bought int default 10) returns text language sql as $f$
  select h || '+' || c || case when h::numeric + c::numeric = p_bought then '' else ' IS NOT ' || p_bought end
    from (select pg_temp.on_hand(p_item) as h, (select trim_scale(coalesce(sum(case when m.to_location_id = pg_temp.place('customer') then m.quantity
             when m.from_location_id = pg_temp.place('customer') then -m.quantity end), 0))::text
            from public.stock_movements m where m.workspace_id = pg_temp.u(101) and m.item_id = pg_temp.u(p_item)) as c) x
$f$;
-- the goods lines of an invoice, each answered with p_goods
create or replace function pg_temp.answers(p_invoice uuid, p_goods text) returns jsonb language sql as $f$
  select coalesce(jsonb_agg(jsonb_build_object('line_id', l #>> '{commercial,line_id}', 'goods', p_goods)), '[]') from public.invoices i, jsonb_array_elements(i.lines) l where i.id = p_invoice
$f$;
create or replace function pg_temp.cancel(p_invoice uuid, p_goods jsonb) returns text language sql as $f$
  select left(pg_temp.run_as(1, format('select public.request_invoice_void_v1(%L, gen_random_uuid(), '''', %L)::text', p_invoice, p_goods)), 60)
$f$;
-- what the person's list says is with them
create or replace function pg_temp.listed() returns text language sql as $f$
  select pg_temp.run_as(1, format('select coalesce(string_agg(concat_ws('' '', x ->> ''name'', x ->> ''quantity''), '', '' order by x ->> ''name''), ''nothing'')
    from jsonb_array_elements(public.goods_with_customer_v1(%L, %L)) x', pg_temp.u(101), pg_temp.u(203)))
$f$;
-- the draft that invoices the goods of a cancelled invoice again, issued: ok and the new invoice kept, or the refusal
create or replace function pg_temp.again(p_invoice uuid, p_keep text default 'i.again') returns text language plpgsql as $f$
declare v_d text; v text;
begin
  v_d := pg_temp.run_as(1, format('select public.draft_goods_again_v1(%L, %L)::text', pg_temp.u(101), p_invoice));
  if v_d like 'ERR%' then return left(v_d, 40); end if;
  v := pg_temp.run_as(1, format('select public.issue_standalone_invoice_v1(%L, %L, (select revision from public.standalone_invoice_drafts where id = %L), gen_random_uuid()) ->> ''invoice_id''', pg_temp.u(101), v_d, v_d));
  if v like 'ERR%' then return left(v, 60); end if;
  perform set_config(p_keep, v, false);
  return 'ok';
end $f$;
-- a return of the listed goods of an invoice, by the stock door
create or replace function pg_temp.receive(p_invoice uuid, p_kind text default 'customer') returns text language sql as $f$
  select left(pg_temp.run_as(1, format('select public.stock_return_v1(%L, gen_random_uuid(), gen_random_uuid(), %L, %L)::text', pg_temp.u(101), p_kind,
    (select jsonb_agg(jsonb_build_object('return_line_id', gen_random_uuid(), 'source_movement_id', o.movement_id, 'quantity', trim_scale(o.still_out)::text,
        'location', pg_temp.loc('MAIN'), 'note', 'Box open'))
       from public.invoice_goods_out(pg_temp.u(101), p_invoice) o where o.still_out > 0))), 9)
$f$;
-- the last return that brought goods of an item back, corrected
create or replace function pg_temp.undone(p_item int) returns text language sql as $f$
  select left(pg_temp.run_as(1, format('select public.stock_return_v1(%L, gen_random_uuid(), gen_random_uuid(), ''correction'', %L)::text', pg_temp.u(101),
    (select jsonb_build_array(jsonb_build_object('return_line_id', gen_random_uuid(), 'source_movement_id', m.id, 'quantity', trim_scale(m.quantity)::text))
       from public.stock_movements m join public.stock_reversals r on r.movement_id = m.id
      where m.item_id = pg_temp.u(p_item) and m.reason = 'return_in' and not exists (select 1 from public.stock_reversals c where c.source_movement_id = m.id) limit 1))), 9)
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── the customer keeps them ──
do $d$ begin perform set_config('i.a', pg_temp.invoice(701, 401, '4'), false); end $d$;
select is(pg_temp.cancel(pg_temp.inv('i.a'), '[]') || '|' || pg_temp.sum(401), 'ERR DKI04 {"reason": "goods_unanswered"} (say for each line |6+4', 'a line without an answer is refused, and nothing moves');
select is(pg_temp.cancel(pg_temp.inv('i.a'), pg_temp.answers(pg_temp.inv('i.a'), 'out')) || '|' || pg_temp.sum(401) || '|' || pg_temp.listed(),
  '{"pending": false}|6+4|Mugs 4', 'cancelled while the customer has them: the shelf does not change, and they are listed');
select is(pg_temp.again(pg_temp.inv('i.a')) || '|' || pg_temp.sum(401) || '|' || pg_temp.listed(), 'ok|6+4|nothing', 'and invoicing again takes nothing twice');
select is(pg_temp.again(pg_temp.inv('i.a')), 'ERR DKI04 {"reason": "goods_not_out"} (n', 'nor are they invoiced a second time');
select is(pg_temp.void(pg_temp.inv('i.again')) || '|' || pg_temp.sum(401) || '|' || pg_temp.listed(), '|10+0|nothing', 'the old call on the new invoice brings the four back, once');

-- ── a part is back before the cancellation, then the rest is received ──
do $d$ begin perform set_config('i.b', pg_temp.invoice(711, 402, '5'), false); end $d$;
select is(pg_temp.back(712, 'customer', pg_temp.inv('i.b'), '2') || '|' || pg_temp.cancel(pg_temp.inv('i.b'), pg_temp.answers(pg_temp.inv('i.b'), 'out')) || '|' || pg_temp.sum(402) || '|' || pg_temp.listed(),
  '{"kind": |{"pending": false}|7+3|Cups 3', 'two of five came back: three are listed');
do $d$ begin perform set_config('i.draft', pg_temp.run_as(1, format('select public.draft_goods_again_v1(%L, %L)::text', pg_temp.u(101), pg_temp.inv('i.b'))), false); end $d$;
select is(pg_temp.receive(pg_temp.inv('i.b')) || '|' || pg_temp.sum(402) || '|' || pg_temp.listed(), '{"kind": |10+0|nothing', 'received back with a place and a condition: they leave the list');
select is(pg_temp.receive(pg_temp.inv('i.b')), 'ERR DKG07', 'and there is nothing to receive a second time');
select is(left(pg_temp.run_as(1, format('select public.issue_standalone_invoice_v1(%L, %L, 1, gen_random_uuid())::text', pg_temp.u(101), current_setting('i.draft'))), 28) || '|' || pg_temp.sum(402),
  'ERR DKI01 line_1_goods_out (|10+0', 'a draft made while they were out no longer invoices them');

-- ── the return of a cancelled invoice is corrected ──
do $d$ begin perform set_config('i.c', pg_temp.invoice(721, 403, '3'), false); perform pg_temp.void(pg_temp.inv('i.c')); end $d$;
select is(pg_temp.undone(403) || '|' || pg_temp.sum(403) || '|' || pg_temp.listed(), '{"kind": |7+3|Plates 3', 'a corrected return says the customer has them: the same list');
select is(pg_temp.receive(pg_temp.inv('i.c')) || '|' || pg_temp.sum(403) || '|' || pg_temp.listed(), '{"kind": |10+0|nothing', 'they are received back from there');
select is(pg_temp.undone(403) || '|' || pg_temp.again(pg_temp.inv('i.c')) || '|' || pg_temp.sum(403) || '|' || pg_temp.listed(), '{"kind": |ok|7+3|nothing', 'corrected once more and invoiced again: nothing leaves twice');

-- ── lots and pieces ──
do $d$ begin perform set_config('i.l', pg_temp.invoice(731, 404, '7'), false); perform set_config('i.p', pg_temp.invoice(741, 406, '2', 'piece', jsonb_build_array(
  jsonb_build_object('tag', 'E28068940000401561D6A001'), jsonb_build_object('tag', 'E28068940000401561D6A002'))), false); end $d$;
do $d$ begin perform set_config('i.value', pg_temp.stock_value(), false); end $d$;
select is(pg_temp.cancel(pg_temp.inv('i.l'), pg_temp.answers(pg_temp.inv('i.l'), 'out')) || '|' || pg_temp.again(pg_temp.inv('i.l'), 'i.l2') || '|' || pg_temp.sum(404) || '|' || pg_temp.lots(404),
  '{"pending": false}|ok|3+7|EARLY:0,LATE:3', 'the lots that left are the lots invoiced again');
select is(pg_temp.cancel(pg_temp.inv('i.p'), pg_temp.answers(pg_temp.inv('i.p'), 'out')) || '|' || pg_temp.again(pg_temp.inv('i.p'), 'i.p2') || '|' || pg_temp.sum(406, 3) || '|' || pg_temp.pieces(406),
  '{"pending": false}|ok|1+2|1 at MAIN, 2 at the customer', 'and the pieces are the same');
select is(pg_temp.stock_value() = current_setting('i.value'), true, 'the value of the stock did not change');
select is(pg_temp.cancel(pg_temp.inv('i.l2'), pg_temp.answers(pg_temp.inv('i.l2'), 'back')) || '|' || pg_temp.sum(404) || '|' || pg_temp.lots(404), '{"pending": false}|10+0|EARLY:5,LATE:5', 'are back: each jar in its lot');

-- ── where goods are delivered on their own ──
update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": true}' where id = pg_temp.u(101);
do $d$ begin perform set_config('i.d', pg_temp.invoice(751, 405, '4'), false); end $d$;
create or replace function pg_temp.deliver(p_invoice uuid, p_qty text) returns text language sql as $f$
  select left(pg_temp.run_as(1, format('select public.deliver_goods_v1(%L, ''invoice'', %L, %L, gen_random_uuid())::text', pg_temp.u(101), p_invoice,
    (select jsonb_build_array(jsonb_build_object('line_id', l #>> '{commercial,line_id}', 'quantity', p_qty)) from public.invoices i, jsonb_array_elements(i.lines) l where i.id = p_invoice))), 9)
$f$;
select is(pg_temp.sum(405) || '|' || left(pg_temp.deliver(pg_temp.inv('i.d'), '3'), 2) || '|' || pg_temp.sum(405), '10+0|{"|7+3', 'three of four are delivered');
select is(pg_temp.cancel(pg_temp.inv('i.d'), pg_temp.answers(pg_temp.inv('i.d'), 'out')) || '|' || pg_temp.sum(405) || '|' || pg_temp.listed(), '{"pending": false}|7+3|Glasses 3', 'the three stay with the customer');
select is(pg_temp.again(pg_temp.inv('i.d'), 'i.d2') || '|' || pg_temp.sum(405) || '|' || pg_temp.deliver(pg_temp.inv('i.d2'), '1') || '|' || pg_temp.sum(405), 'ok|7+3|ERR DKJ03|7+3', 'invoiced again they are delivered already: nothing more leaves');
select is(pg_temp.void(pg_temp.inv('i.d2')) || '|' || pg_temp.sum(405) || '|' || pg_temp.listed(), '|10+0|nothing', 'an app of before cancels that one: they come back');

select * from finish();
rollback;
