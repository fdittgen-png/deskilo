-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4558 (A1; 1043): an issued invoice without a month is corrected by a credit note that cites it and the lines it
-- credits, and the goods it credits come back. A credit note is an invoice of its own with a negative total; a line is
-- credited at most for what is left of it; the credits of a line add up to the line; the goods come back as far as the
-- credited share of the sale is not back yet, by whichever door (the stock's own return, the void, a credit note), so
-- nothing comes back twice. Each scenario has an item of its own, ten received. Rolled back.
begin;
select plan(31);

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
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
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
-- the first line of an invoice, by its line id
create or replace function pg_temp.line(p_invoice uuid) returns text language sql stable as $f$
  select lines -> 0 #>> '{commercial,line_id}' from public.invoices where id = p_invoice
$f$;
-- a credit note of [p_qty] of the invoice's first line: the answer, or ERR and its code and detail
create or replace function pg_temp.credit(p_req int, p_invoice uuid, p_qty text) returns text language sql as $f$
  select pg_temp.run_as(1, format('select public.issue_invoice_credit_note_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), p_invoice,
    pg_temp.u(p_req), jsonb_build_array(jsonb_build_object('line_id', pg_temp.line(p_invoice), 'quantity', p_qty))))
$f$;
-- the credit note a credit answered, or null
create or replace function pg_temp.cn(p_answer text) returns uuid language sql stable as $f$
  select case when p_answer like '{%' then (p_answer::jsonb ->> 'invoice_id')::uuid end
$f$;
create or replace function pg_temp.total(p_invoice uuid) returns text language sql as $f$
  select total_cents::text from public.invoices where id = p_invoice
$f$;
-- a return of an invoice's first sale movement by the stock door, back to MAIN
create or replace function pg_temp.back(p_req int, p_invoice uuid, p_qty text) returns text language sql as $f$
  select left(pg_temp.run_as(1, format('select public.stock_return_v1(%L, %L, %L, ''customer'', %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req),
    pg_temp.u(p_req + 10000), jsonb_build_array(jsonb_build_object(
      'return_line_id', pg_temp.u(p_req + 20000),
      'source_movement_id', (select m.id from public.stock_movements m where m.invoice_id = p_invoice and m.reason = 'sale' order by m.line_no, m.part limit 1),
      'quantity', p_qty, 'location', pg_temp.loc('MAIN'))))), 9)
$f$;
create or replace function pg_temp.void(p_invoice uuid) returns text language sql as $f$
  select pg_temp.run_as(1, format('select public.void_invoice(%L)::text', p_invoice))
$f$;
create or replace function pg_temp.pieces(p_item int) returns text language sql as $f$
  select count(*) filter (where location_id = pg_temp.loc('MAIN')) || ' at MAIN, '
         || count(*) filter (where location_id = pg_temp.place('customer')) || ' at the customer'
    from public.stock_tagged_units where workspace_id = pg_temp.u(101) and item_id = pg_temp.u(p_item)
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'credit' || n || '@example.test', '', now(), now(), now() from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Credit notes', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "services": true, "stockManagement": true, "stockLots": true, "stockTags": true, "stockReturns": true, "numberSequences": true}',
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
  (pg_temp.u(404), pg_temp.u(101), 'Bowls', 1000, true, 'piece', 'none', true, 'none', null),
  (pg_temp.u(405), pg_temp.u(101), 'Glasses', 1000, true, 'piece', 'none', true, 'none', null),
  (pg_temp.u(406), pg_temp.u(101), 'Baskets', 4000, true, 'piece', 'serial', true, 'per_unit', null);
insert into public.item_units (workspace_id, item_id, unit, factor_num, factor_den) values (pg_temp.u(101), pg_temp.u(405), 'box', 6, 1);

-- ── the stock: ten of each, three named baskets ──
select ok(pg_temp.run_as(1, format('select public.stock_move_v1(%L, %L, %L::jsonb, ''receipt'')::text', pg_temp.u(101), pg_temp.u(901), jsonb_build_array(
  jsonb_build_object('item_id', pg_temp.u(401), 'quantity', '10', 'from', pg_temp.place('supplier'), 'to', pg_temp.loc('MAIN')),
  jsonb_build_object('item_id', pg_temp.u(402), 'quantity', '10', 'from', pg_temp.place('supplier'), 'to', pg_temp.loc('MAIN')),
  jsonb_build_object('item_id', pg_temp.u(403), 'quantity', '10', 'from', pg_temp.place('supplier'), 'to', pg_temp.loc('MAIN')),
  jsonb_build_object('item_id', pg_temp.u(404), 'quantity', '10', 'from', pg_temp.place('supplier'), 'to', pg_temp.loc('MAIN')),
  jsonb_build_object('item_id', pg_temp.u(405), 'quantity', '10', 'from', pg_temp.place('supplier'), 'to', pg_temp.loc('MAIN')),
  jsonb_build_object('item_id', pg_temp.u(406), 'quantity', '3', 'from', pg_temp.place('supplier'), 'to', pg_temp.loc('MAIN'),
                     'units', jsonb_build_array(jsonb_build_object('tag', 'E28068940000401561D6B001'), jsonb_build_object('tag', 'E28068940000401561D6B002'),
                                                jsonb_build_object('tag', 'E28068940000401561D6B003')),
                     'new_lot', jsonb_build_object('code', 'BASKETS', 'total_cost_minor', 9000))))) like '{%',
  'fixture: the goods are received at MAIN');

-- ── F: off until asked for ──
do $d$ begin perform set_config('i.a', pg_temp.invoice(701, 401, '4'), false); end $d$;
select is(pg_temp.credit(709, pg_temp.inv('i.a'), '1'), 'ERR DKI01 invoice_feature_disabled',
  'F with the feature off an invoice is not credited: ' || current_setting('i.a'));
update public.workspaces set feature_flags = feature_flags || '{"invoiceCreditNotes": true}' where id = pg_temp.u(101);
-- the owner's own series for credit notes
select ok(public.next_document_number(pg_temp.u(101), 'credit_note') like 'CN-%', 'fixture: the business has a credit note series');

-- ── A: the whole invoice is credited ──
do $d$ begin perform set_config('c.a', pg_temp.credit(702, pg_temp.inv('i.a'), '4'), false); end $d$;
select is(pg_temp.total(pg_temp.cn(current_setting('c.a'))) || '|' || pg_temp.total(pg_temp.inv('i.a')), '-4800|4800',
  'A the credit note of four mugs is the invoice''s total, negative: ' || current_setting('c.a'));
select ok((select number like 'CN-%' and credit_of_invoice_id = pg_temp.inv('i.a') and source = 'standalone' and kind = 'full'
                  and voided_at is null and service_date is not null and due_on is not null
             from public.invoices where id = pg_temp.cn(current_setting('c.a'))),
  'A it takes the credit note series and names the invoice it credits');
select is((select l #>> '{commercial,credits_line_id}' from public.invoices i, jsonb_array_elements(i.lines) l
            where i.id = pg_temp.cn(current_setting('c.a'))), pg_temp.line(pg_temp.inv('i.a')),
  'A its line names the line it credits');
select is(pg_temp.run_as(1, format('select public.verify_invoice_signature(%L)', pg_temp.cn(current_setting('c.a')))), 'verified',
  'A its signature verifies like any invoice''s');
select is(pg_temp.on_hand(401), '10', 'A the four mugs are back at MAIN');
select is((select string_agg(trim_scale(m.quantity)::text || ' ' || m.reason || ' line ' || (m.invoice_line_id::text = (
                    select l #>> '{commercial,line_id}' from public.invoices i, jsonb_array_elements(i.lines) l where i.id = m.invoice_id))::text, ',')
             from public.stock_movements m where m.invoice_id = pg_temp.cn(current_setting('c.a'))), '4 return_in line true',
  'A one return_in of four, linked to the credit note and its line');
select is(pg_temp.credit(702, pg_temp.inv('i.a'), '4')::jsonb ->> 'replayed', 'true', 'A the same request answers the same credit note');
select is((select count(*)::int from public.invoices where credit_of_invoice_id = pg_temp.inv('i.a')) || '|' || pg_temp.on_hand(401), '1|10',
  'A and writes nothing twice');
select is(pg_temp.credit(703, pg_temp.inv('i.a'), '1'), 'ERR DKI01 line_1_quantity_over', 'A nothing more of that line can be credited');

-- ── B: credited in two parts ──
do $d$ begin perform set_config('i.b', pg_temp.invoice(711, 402, '3'), false); end $d$;
do $d$ begin perform set_config('c.b1', pg_temp.credit(712, pg_temp.inv('i.b'), '1'), false); end $d$;
select is(pg_temp.total(pg_temp.cn(current_setting('c.b1'))) || '|' || pg_temp.on_hand(402), '-1200|8',
  'B one cup of three is credited and comes back: ' || current_setting('i.b'));
select is((select t ->> 'net_cents' || '/' || (t ->> 'vat_cents') || '/' || (t ->> 'gross_cents') || ' at ' || trim_scale((t ->> 'percent')::numeric)
             from public.invoices i, jsonb_array_elements(i.vat_totals) t where i.id = pg_temp.cn(current_setting('c.b1'))),
  '-1000/-200/-1200 at 20', 'B its VAT breakdown is the credited line''s, negative');
select is(pg_temp.credit(713, pg_temp.inv('i.b'), '3'), 'ERR DKI01 line_1_quantity_over', 'B three more cannot be credited: two are left');
do $d$ begin perform set_config('c.b2', pg_temp.credit(714, pg_temp.inv('i.b'), '2'), false); end $d$;
select is(pg_temp.total(pg_temp.cn(current_setting('c.b2'))) || '|' || pg_temp.on_hand(402), '-2400|10', 'B the other two are credited and come back');
select is((select sum(total_cents)::int from public.invoices where credit_of_invoice_id = pg_temp.inv('i.b')) + 3600, 0,
  'B the credits of the invoice add up to it');

-- ── C: one comes back by the stock door, then the invoice is credited ──
do $d$ begin perform set_config('i.c', pg_temp.invoice(721, 403, '2'), false); end $d$;
select is(pg_temp.back(722, pg_temp.inv('i.c'), '1') || '|' || pg_temp.on_hand(403), '{"kind": |9',
  'C the customer brings one plate back: ' || current_setting('i.c'));
select is(pg_temp.total(pg_temp.cn(pg_temp.credit(723, pg_temp.inv('i.c'), '2'))) || '|' || pg_temp.on_hand(403), '-2400|10',
  'C a credit of both refunds both and brings back only the one still at the customer');

-- ── D: an invoice marked erroneous is not credited ──
do $d$ begin perform set_config('i.d', pg_temp.invoice(731, 404, '2'), false); end $d$;
select is(pg_temp.void(pg_temp.inv('i.d')) || '|' || pg_temp.credit(732, pg_temp.inv('i.d'), '1') || '|' || pg_temp.on_hand(404),
  '|ERR DKI03 {"reason": "voided"}|10', 'D the void brought the bowls back, and a credit of it is refused: ' || current_setting('i.d'));

-- ── E: a credited invoice is not marked erroneous ──
do $d$ begin perform set_config('i.e', pg_temp.invoice(735, 404, '4'), false); end $d$;
do $d$ begin perform set_config('c.e', pg_temp.credit(736, pg_temp.inv('i.e'), '1'), false); end $d$;
select is(pg_temp.total(pg_temp.cn(current_setting('c.e'))) || '|' || pg_temp.on_hand(404), '-1200|7',
  'E one bowl of four is credited and comes back: ' || current_setting('i.e'));
select is(pg_temp.void(pg_temp.inv('i.e')) || '|' || pg_temp.on_hand(404) || '|'
          || (select (voided_at is null)::text from public.invoices where id = pg_temp.inv('i.e')),
  'ERR DKI04 {"reason": "credited"}|7|true', 'E a credited invoice is not marked erroneous, and nothing moves');

-- ── V: a credit note marked erroneous gives its quantity back; its goods stay back ──
select is(pg_temp.void(pg_temp.cn(current_setting('c.e'))) || '|' || pg_temp.on_hand(404), '|7',
  'V the credit note is marked erroneous: the bowl it brought back stays at MAIN');
select is(pg_temp.total(pg_temp.cn(pg_temp.credit(737, pg_temp.inv('i.e'), '4'))) || '|' || pg_temp.on_hand(404), '-4800|10',
  'V all four can be credited again, and only the three still out come back');

-- ── G: what cannot be credited ──
select is(pg_temp.run_as(1, format('select public.issue_invoice_credit_note_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.inv('i.b'),
    pg_temp.u(741), jsonb_build_array(jsonb_build_object('line_id', pg_temp.u(999), 'quantity', '1'),
                                      jsonb_build_object('line_id', pg_temp.line(pg_temp.inv('i.b')), 'quantity', 'two')))),
  'ERR DKI01 line_1_unknown,line_2_quantity', 'G a line not on the invoice and a quantity that is no number are named');
select is(pg_temp.run_as(1, format('select public.issue_invoice_credit_note_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101),
    pg_temp.cn(current_setting('c.a')), pg_temp.u(742), jsonb_build_array(jsonb_build_object('line_id', pg_temp.line(pg_temp.cn(current_setting('c.a'))), 'quantity', '1')))),
  'ERR DKI01 not_creditable', 'G a credit note is not credited');
select is(pg_temp.run_as(3, format('select public.issue_invoice_credit_note_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.inv('i.b'),
    pg_temp.u(743), jsonb_build_array(jsonb_build_object('line_id', pg_temp.line(pg_temp.inv('i.b')), 'quantity', '1'))))
  like 'ERR %', true, 'G a member who may not issue invoices cannot issue a credit note');

-- ── P: pieces come back whole ──
do $d$ begin perform set_config('i.p', pg_temp.invoice(751, 406, '2', 'piece', jsonb_build_array(
  jsonb_build_object('tag', 'E28068940000401561D6B001'), jsonb_build_object('tag', 'E28068940000401561D6B002'))), false); end $d$;
select is(pg_temp.pieces(406), '1 at MAIN, 2 at the customer', 'P two named baskets are sold: ' || current_setting('i.p'));
select is(pg_temp.total(pg_temp.cn(pg_temp.credit(752, pg_temp.inv('i.p'), '1'))) || '|' || pg_temp.pieces(406), '-1200|2 at MAIN, 1 at the customer',
  'P one is credited and one piece comes back');

-- ── U: a line in another unit of the item ──
do $d$ begin perform set_config('i.u', pg_temp.invoice(761, 405, '1', 'box'), false); end $d$;
select is(pg_temp.on_hand(405) || '|' || pg_temp.total(pg_temp.cn(pg_temp.credit(762, pg_temp.inv('i.u'), '1'))) || '|' || pg_temp.on_hand(405), '4|-1200|10',
  'U a box credited brings its six glasses back: ' || current_setting('i.u'));

-- ── the one bound: no sale has more back than it sold ──
select is((select count(*)::int from public.stock_movements x
            where x.workspace_id = pg_temp.u(101) and x.reason = 'sale'
              and (select coalesce(sum(r.quantity), 0) from public.stock_reversals r where r.source_movement_id = x.id) > x.quantity), 0,
  'no sale of the business has more back than it sold');

select * from finish();
rollback;
