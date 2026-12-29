-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Cancelling a credit note says where its goods are, for every kind of goods: lots, named pieces, a variant, an item made of
-- others, goods in another place, goods moved away since, goods that left with the invoice, goods delivered on their own and sent
-- again, and an approval that waits. After every step the shelf and the customer are together what was bought, and the
-- shelf is worth what its goods cost. Rolled back.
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
        '{"invoicing": true, "standaloneInvoicing": true, "services": true, "stockManagement": true, "stockLots": true, "stockTags": true, "stockReturns": true, "stockRecipes": true, "invoiceCreditNotes": true}',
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

-- a variant of one item, and a set made of two plates and a cup
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable, tag_mode, vat_rate_id) values
  (pg_temp.u(407), pg_temp.u(101), 'Shirts', 1000, true, 'piece', 'none', true, 'none', null),
  (pg_temp.u(408), pg_temp.u(101), 'Set', 3000, true, 'piece', 'none', true, 'none', null);
insert into public.item_variants (id, workspace_id, item_id, canonical, active) values (pg_temp.u(451), pg_temp.u(101), pg_temp.u(407), 'colour:red', true);
insert into public.item_compositions (id, workspace_id, item_id, revision, valid_from) values (pg_temp.u(461), pg_temp.u(101), pg_temp.u(408), 1, '2026-01-01');
insert into public.item_composition_parts (workspace_id, composition_id, position, component_item_id, quantity, unit, waste_percent) values
  (pg_temp.u(101), pg_temp.u(461), 0, pg_temp.u(403), 2, 'piece', 0), (pg_temp.u(101), pg_temp.u(461), 1, pg_temp.u(402), 1, 'piece', 0);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), true, true, 'active', '2026-01-01');
insert into public.stock_locations (id, workspace_id, code, name, kind) values (pg_temp.u(471), pg_temp.u(101), 'CELLAR', 'Cellar', 'warehouse');

-- ── the stock: ten of each, the honey in two lots at 3.00 a jar ──
select ok(pg_temp.run_as(1, format('select public.stock_move_v1(%L, %L, %L::jsonb, ''receipt'')::text', pg_temp.u(101), pg_temp.u(901), jsonb_build_array(
  jsonb_build_object('item_id', pg_temp.u(401), 'quantity', '10', 'from', pg_temp.place('supplier'), 'to', pg_temp.loc('MAIN')),
  jsonb_build_object('item_id', pg_temp.u(402), 'quantity', '10', 'from', pg_temp.place('supplier'), 'to', pg_temp.loc('MAIN')),
  jsonb_build_object('item_id', pg_temp.u(403), 'quantity', '10', 'from', pg_temp.place('supplier'), 'to', pg_temp.loc('MAIN')),
  jsonb_build_object('item_id', pg_temp.u(407), 'variant_id', pg_temp.u(451), 'quantity', '10', 'from', pg_temp.place('supplier'), 'to', pg_temp.loc('MAIN'), 'new_lot', '{"total_cost_minor": 5000}'::jsonb),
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
-- what the shelf is worth: a jar of honey 3.00, a basket 30.00, a red shirt 5.00, and nothing else has a cost
create or replace function pg_temp.worth() returns text language sql as $f$
  select case when v::numeric = w then 'worth its goods' else 'worth ' || v || ' and not ' || w end
    from (select pg_temp.stock_value() as v, pg_temp.on_hand(404)::numeric * 300 + pg_temp.on_hand(406)::numeric * 3000 + pg_temp.on_hand(407)::numeric * 500 as w) x
$f$;
-- the goods lines of an invoice, each answered with p_goods
create or replace function pg_temp.answers(p_invoice uuid, p_goods text) returns jsonb language sql as $f$
  select coalesce(jsonb_agg(jsonb_build_object('line_id', l #>> '{commercial,line_id}', 'goods', p_goods)), '[]') from public.invoices i, jsonb_array_elements(i.lines) l where i.id = p_invoice
$f$;
create or replace function pg_temp.cancel(p_invoice uuid, p_goods jsonb) returns text language sql as $f$
  select left(pg_temp.run_as(1, format('select public.request_invoice_void_v1(%L, gen_random_uuid(), '''', %L)::text', p_invoice, p_goods)), 60)
$f$;
-- a credit note for this many of the only line of an invoice, its goods to p_goods; kept as p_keep
create or replace function pg_temp.credit(p_invoice uuid, p_qty text, p_keep text, p_goods jsonb default '{"to": "origin"}') returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.run_as(1, format('select public.issue_invoice_credit_note_v1(p_workspace_id => %L, p_invoice_id => %L, p_request_id => gen_random_uuid(), p_lines => %L, p_reason => %L, p_goods => %L) ->> ''invoice_id''',
    pg_temp.u(101), p_invoice, (select jsonb_build_array(jsonb_build_object('line_id', i.lines #>> '{0,commercial,line_id}', 'quantity', p_qty)) from public.invoices i where i.id = p_invoice), 'Scratched', p_goods));
  if v like 'ERR%' then return left(v, 80); end if;
  perform set_config(p_keep, v, false);
  return 'ok';
end $f$;
-- what the question shows of a note
create or replace function pg_temp.asks(p_note uuid) returns text language sql as $f$
  select pg_temp.run_as(1, format('select coalesce(string_agg(concat_ws('' '', x ->> ''name'', x ->> ''quantity'', x ->> ''place'', x ->> ''may_go_again''), '', ''), ''nothing'') from jsonb_array_elements(public.credit_note_goods_v1(%L, %L)) x', pg_temp.u(101), p_note))
$f$;
-- whether a document still stands, and how often the variant was put back with the customer
create or replace function pg_temp.live(p_key text) returns text language sql as $f$ select (i.voided_at is null)::text from public.invoices i where i.id = pg_temp.inv(p_key) $f$;
create or replace function pg_temp.red_shirts() returns text language sql as $f$
  select count(*)::text from public.stock_movements m where m.item_id = pg_temp.u(407) and m.reason = 'correction' and m.variant_id = pg_temp.u(451) $f$;
-- this many of an item sold to somebody else meanwhile
create or replace function pg_temp.moved(p_item int, p_qty text) returns text language sql as $f$
  select case when pg_temp.invoice((random() * 1000000)::int + 100000, p_item, p_qty) ~ '^[0-9a-f-]{36}$' then 'sold' else 'refused' end
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── goods that left with the invoice itself ──
do $d$ begin perform set_config('i.a', pg_temp.invoice(701, 401, '5'), false); end $d$;
select is(pg_temp.credit(pg_temp.inv('i.a'), '2', 'n.a') || '|' || pg_temp.sum(401) || '|' || pg_temp.asks(pg_temp.inv('n.a')), 'ok|7+3|Mugs 2 MAIN false', 'they cannot be sent again, and the question says so');
select is(pg_temp.cancel(pg_temp.inv('n.a'), pg_temp.answers(pg_temp.inv('n.a'), 'here')) || '|' || pg_temp.sum(401) || '|' || (select count(*) from public.stock_reversals r where r.goods_again), '{"pending": false}|7+3|0', 'they stay here, and nothing is marked');

-- ── lots, pieces, a variant, an item made of others ──
do $d$ begin perform set_config('i.value', pg_temp.stock_value(), false); perform set_config('i.l', pg_temp.invoice(711, 404, '7'), false); perform set_config('i.lots', pg_temp.lots(404), false); end $d$;
select is(pg_temp.credit(pg_temp.inv('i.l'), '6', 'n.l') || '|' || pg_temp.sum(404) || '|' || pg_temp.cancel(pg_temp.inv('n.l'), pg_temp.answers(pg_temp.inv('n.l'), 'gone')) || '|' || pg_temp.sum(404) || '|' || (pg_temp.lots(404) = current_setting('i.lots')) || '|' || pg_temp.worth(),
  'ok|9+1|{"pending": false}|3+7|true|worth its goods', 'each jar goes back out of its lot');
do $d$ begin perform set_config('i.p', pg_temp.invoice(721, 406, '2', 'piece', jsonb_build_array(jsonb_build_object('tag', 'E28068940000401561D6A001'), jsonb_build_object('tag', 'E28068940000401561D6A002'))), false); end $d$;
select is(pg_temp.credit(pg_temp.inv('i.p'), '1', 'n.p') || '|' || pg_temp.pieces(406) || '|' || pg_temp.cancel(pg_temp.inv('n.p'), pg_temp.answers(pg_temp.inv('n.p'), 'gone')) || '|' || pg_temp.pieces(406) || '|' || pg_temp.worth(),
  'ok|2 at MAIN, 1 at the customer|{"pending": false}|1 at MAIN, 2 at the customer|worth its goods', 'the named piece goes out again');
select is(pg_temp.credit(pg_temp.inv('i.p'), '1', 'n.p2') || '|' || pg_temp.pieces(406) || '|' || pg_temp.sum(406, 3) || '|' || pg_temp.cancel(pg_temp.inv('n.p2'), pg_temp.answers(pg_temp.inv('n.p2'), 'gone')) || '|' || pg_temp.sum(406, 3),
  'ok|2 at MAIN, 1 at the customer|2+1|{"pending": false}|1+2', 'credited anew, one piece comes back, once');
select is(pg_temp.cancel(pg_temp.inv('i.p'), pg_temp.answers(pg_temp.inv('i.p'), 'back')) || '|' || pg_temp.pieces(406) || '|' || pg_temp.sum(406, 3), '{"pending": false}|3 at MAIN, 0 at the customer|3+0', 'and the invoice cancelled brings both back');
do $d$ begin perform set_config('i.v', (select pg_temp.run_as(1, format('select public.issue_standalone_invoice_v1(%L, %L, 1, gen_random_uuid()) ->> ''invoice_id''', pg_temp.u(101), d::jsonb ->> 'draft_id'))
  from pg_temp.run_as(1, format('select public.save_standalone_invoice_draft_v1(%L, null, null, %L, %L, %L, '''', '''', %L)::text', pg_temp.u(101), pg_temp.u(203), pg_temp.today(), pg_temp.today() + 30,
    jsonb_build_array(pg_temp.goods(407, '4') || jsonb_build_object('variant_id', pg_temp.u(451))))) d), false); end $d$;
select is(pg_temp.credit(pg_temp.inv('i.v'), '3', 'n.v') || '|' || pg_temp.sum(407) || '|' || pg_temp.cancel(pg_temp.inv('n.v'), pg_temp.answers(pg_temp.inv('n.v'), 'gone')) || '|' || pg_temp.sum(407) || '|' ||
  pg_temp.red_shirts() || '|' || pg_temp.worth(), 'ok|9+1|{"pending": false}|6+4|1|worth its goods', 'a variant goes out as the variant');
do $d$ begin perform set_config('i.s', pg_temp.invoice(731, 408, '3'), false); end $d$;
select is(pg_temp.credit(pg_temp.inv('i.s'), '1', 'n.s') || '|' || pg_temp.sum(403) || '|' || pg_temp.sum(402) || '|' || pg_temp.asks(pg_temp.inv('n.s')), 'ok|6+4|8+2|Set 1 MAIN false', 'an item made of others is asked about as the one set it is');
select is(pg_temp.cancel(pg_temp.inv('n.s'), pg_temp.answers(pg_temp.inv('n.s'), 'gone')) || '|' || pg_temp.sum(403) || '|' || pg_temp.sum(402), '{"pending": false}|4+6|7+3', 'and all its parts go out again');

-- ── another place, and goods moved away since ──
do $d$ begin perform set_config('i.o', pg_temp.invoice(741, 405, '5'), false); end $d$;
select is(pg_temp.credit(pg_temp.inv('i.o'), '2', 'n.o', jsonb_build_object('to', 'place', 'location_id', pg_temp.u(471))) || '|' || pg_temp.asks(pg_temp.inv('n.o')) || '|' || pg_temp.cancel(pg_temp.inv('n.o'), pg_temp.answers(pg_temp.inv('n.o'), 'gone'))
  || '|' || pg_temp.sum(405) || '|' || (select trim_scale(coalesce(sum(b.quantity), 0)) from public.stock_balances b where b.item_id = pg_temp.u(405) and b.location_id = pg_temp.u(471)), 'ok|Glasses 2 Cellar false|{"pending": false}|5+5|0', 'they leave from the place they came to');
select is(pg_temp.credit(pg_temp.inv('i.o'), '2', 'n.o2') || '|' || pg_temp.moved(405, '6') || '|' || pg_temp.on_hand(405) || '|' || pg_temp.cancel(pg_temp.inv('n.o2'), pg_temp.answers(pg_temp.inv('n.o2'), 'gone')) || '|' || pg_temp.on_hand(405)
  || '|' || pg_temp.live('n.o2'), 'ok|sold|1|ERR DKI04 {"goods": "Glasses", "place": "MAIN", "reason": "g|1|true', 'too few are there: refused with the goods named, nothing moved, nothing cancelled');

-- ── delivered on their own: what stays here is sent again ──
update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": true}' where id = pg_temp.u(101);
-- this many of the only line of an invoice delivered, the pieces named where p_picks says so
create or replace function pg_temp.sends(p_invoice uuid, p_qty text, p_picks jsonb default null) returns text language sql as $f$
  select case when v like '{%' then 'sent' else left(v, 9) end from (select pg_temp.run_as(1, format('select public.deliver_goods_v1(%L, ''invoice'', %L, %L, gen_random_uuid())::text', pg_temp.u(101), p_invoice,
    (select jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('line_id', i.lines #>> '{0,commercial,line_id}', 'quantity', p_qty, 'picks', p_picks))) from public.invoices i where i.id = p_invoice))) as v) x
$f$;
-- how much of an invoice is still to be sent
create or replace function pg_temp.to_send(p_invoice uuid) returns text language sql as $f$
  select trim_scale((i.lines #>> '{0,commercial,quantity}')::numeric - coalesce((select sum(g.delivered) from public.goods_delivered(pg_temp.u(101), 'invoice', i.id) g), 0)) || ' to send' from public.invoices i where i.id = p_invoice
$f$;
-- the named pieces of the baskets that are with the customer
create or replace function pg_temp.away() returns text language sql as $f$
  select coalesce(string_agg(right(g.code, 1), '' order by g.code), 'none') from public.stock_tagged_units u join public.stock_tags g on g.piece_id = u.id where u.item_id = pg_temp.u(406) and u.location_id = pg_temp.place('customer')
$f$;
create or replace function pg_temp.stays(p_note uuid) returns text language sql as $f$ select pg_temp.cancel(p_note, pg_temp.answers(p_note, 'here')) $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;
do $d$ begin perform set_config('i.p3', pg_temp.invoice(761, 406, '2', 'piece', jsonb_build_array(jsonb_build_object('tag', 'E28068940000401561D6A001'), jsonb_build_object('tag', 'E28068940000401561D6A002'))), false); end $d$;
select is(pg_temp.sends(pg_temp.inv('i.p3'), '2') || '|' || pg_temp.away() || '|' || pg_temp.credit(pg_temp.inv('i.p3'), '2', 'n.p3') || '|' || pg_temp.asks(pg_temp.inv('n.p3')) || '|' || pg_temp.stays(pg_temp.inv('n.p3'))
  || '|' || pg_temp.away() || '|' || pg_temp.to_send(pg_temp.inv('i.p3')) || '|' || pg_temp.worth(), 'sent|12|ok|Baskets 2 MAIN true|{"pending": false}|none|2 to send|worth its goods', 'both pieces the invoice names came back: the whole line can be sent again');
select is(pg_temp.sends(pg_temp.inv('i.p3'), '1') || '|' || pg_temp.sends(pg_temp.inv('i.p3'), '2') || '|' || pg_temp.away() || '|' || pg_temp.sum(406, 3) || '|' || pg_temp.to_send(pg_temp.inv('i.p3')) || '|' || pg_temp.worth(),
  'ERR DKJ04|sent|12|1+2|0 to send|worth its goods', 'and is sent whole, the same two pieces');
select is(pg_temp.credit(pg_temp.inv('i.p3'), '1', 'n.p4') || '|' || pg_temp.asks(pg_temp.inv('n.p4')) || '|' || pg_temp.stays(pg_temp.inv('n.p4')) || '|' || pg_temp.sum(406, 3) || '|' || pg_temp.to_send(pg_temp.inv('i.p3')),
  'ok|Baskets 1 MAIN false|{"pending": false}|2+1|0 to send', 'only one of the two came back: it stays here and is not open');
do $d$ begin perform set_config('i.p5', pg_temp.invoice(762, 406, '2'), false); end $d$;
select is(pg_temp.sends(pg_temp.inv('i.p5'), '2', (select jsonb_agg(jsonb_build_object('piece_id', u.id) order by u.id) from public.stock_tagged_units u where u.item_id = pg_temp.u(406) and u.location_id = pg_temp.loc('MAIN'))) || '|' || pg_temp.away()
  || '|' || pg_temp.credit(pg_temp.inv('i.p5'), '1', 'n.p5') || '|' || pg_temp.asks(pg_temp.inv('n.p5')) || '|' || pg_temp.stays(pg_temp.inv('n.p5')) || '|' || pg_temp.sum(406, 3) || '|' || pg_temp.to_send(pg_temp.inv('i.p5')),
  'sent|123|ok|Baskets 1 MAIN true|{"pending": false}|1+2|1 to send', 'pieces named only when they were sent: one of them can go again by itself');
select is(pg_temp.sends(pg_temp.inv('i.p5'), '1', (select jsonb_agg(jsonb_build_object('piece_id', u.id)) from public.stock_tagged_units u where u.item_id = pg_temp.u(406) and u.location_id = pg_temp.loc('MAIN'))) || '|' || pg_temp.away() || '|' || pg_temp.sum(406, 3) || '|' || pg_temp.worth(),
  'sent|123|0+3|worth its goods', 'and does');
do $d$ begin perform set_config('i.l2', pg_temp.invoice(763, 404, '3'), false); perform pg_temp.sends(pg_temp.inv('i.l2'), '3'); perform set_config('i.lots', coalesce(pg_temp.lots(404), 'none'), false); end $d$;
select is(pg_temp.sum(404) || '|' || pg_temp.credit(pg_temp.inv('i.l2'), '2', 'n.l2') || '|' || pg_temp.stays(pg_temp.inv('n.l2')) || '|' || pg_temp.sum(404) || '|' || pg_temp.to_send(pg_temp.inv('i.l2')) || '|' || pg_temp.worth()
  || '|' || pg_temp.sends(pg_temp.inv('i.l2'), '2') || '|' || pg_temp.sum(404) || '|' || (coalesce(pg_temp.lots(404), 'none') = current_setting('i.lots')) || '|' || pg_temp.worth(),
  '0+10|ok|{"pending": false}|2+8|2 to send|worth its goods|sent|0+10|true|worth its goods', 'jars of a lot stay here, are worth what they cost, and are sent again out of it');
do $d$ begin perform set_config('i.v2', (select pg_temp.run_as(1, format('select public.issue_standalone_invoice_v1(%L, %L, 1, gen_random_uuid()) ->> ''invoice_id''', pg_temp.u(101), d::jsonb ->> 'draft_id'))
  from pg_temp.run_as(1, format('select public.save_standalone_invoice_draft_v1(%L, null, null, %L, %L, %L, '''', '''', %L)::text', pg_temp.u(101), pg_temp.u(203), pg_temp.today(), pg_temp.today() + 30,
    jsonb_build_array(pg_temp.goods(407, '4') || jsonb_build_object('variant_id', pg_temp.u(451))))) d), false); end $d$;
select is(pg_temp.sends(pg_temp.inv('i.v2'), '4') || '|' || pg_temp.credit(pg_temp.inv('i.v2'), '3', 'n.v2') || '|' || pg_temp.stays(pg_temp.inv('n.v2')) || '|' || pg_temp.sum(407) || '|' || pg_temp.to_send(pg_temp.inv('i.v2')) || '|' || pg_temp.worth()
  || '|' || pg_temp.sends(pg_temp.inv('i.v2'), '3') || '|' || pg_temp.sum(407) || '|' || pg_temp.worth(), 'sent|ok|{"pending": false}|5+5|3 to send|worth its goods|sent|2+8|worth its goods', 'a variant stays and goes again as the variant');
update public.workspaces set feature_flags = feature_flags - 'goodsDelivery' where id = pg_temp.u(101);

-- ── an approval that waits ──
insert into public.validation_policies (workspace_id, event_type, required_count, admins_may_validate) values (pg_temp.u(101), 'invoice_void', 1, true);
create or replace function pg_temp.approved() returns text language sql as $f$
  select left(pg_temp.run_as(2, format('select public.respond_to_event(%L, true)::text', (select e.id from public.events e where e.type = 'invoice_void' and e.status = 'pending' order by e.created_at desc, e.id limit 1))), 60)
$f$;
do $d$ begin perform set_config('i.w', pg_temp.invoice(751, 401, '4'), false); perform pg_temp.credit(pg_temp.inv('i.w'), '3', 'n.w'); end $d$;
select is(left(pg_temp.cancel(pg_temp.inv('n.w'), pg_temp.answers(pg_temp.inv('n.w'), 'gone')), 14) || '|' || pg_temp.sum(401) || '|' || left(pg_temp.approved(), 40) || '|' || pg_temp.sum(401), '{"pending": tr|6+4||3+7', 'approved, it does what was answered');
do $d$ begin perform pg_temp.credit(pg_temp.inv('i.w'), '3', 'n.w2'); perform pg_temp.cancel(pg_temp.inv('n.w2'), pg_temp.answers(pg_temp.inv('n.w2'), 'gone')); perform pg_temp.moved(401, '5'); end $d$;
select is(pg_temp.approved() || '|' || pg_temp.on_hand(401) || '|' || pg_temp.live('n.w2'), 'ERR DKI04 {"goods": "Mugs", "place": "MAIN", "reason": "good|1|true', 'refused when the goods are gone meanwhile');

select * from finish();
rollback;
