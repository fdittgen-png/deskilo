-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4372 (1066): the till sells tagged pieces and takes them back. A piece sold leaves stock as sold; a piece sold, or
-- in another receipt that finalized first, is refused; the counter's return of a correction names the pieces that come
-- back: one the corrected line sold and still at the customer, as many as come back, each once. It re-enters stock at
-- the place named; a piece never sold, sold on another line, or back already is refused with its tag. Rolled back.
begin;
select plan(14);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.run_as(p_user uuid, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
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
create or replace function pg_temp.tag(n int) returns text language sql immutable as $f$
  select 'E28068940000401561D6CC0' || n
$f$;
create or replace function pg_temp.units(p_tags int[]) returns text language sql immutable as $f$
  select coalesce(string_agg(format('{"tag": "%s"}', pg_temp.tag(t)), ', ' order by o), '') from unnest(p_tags) with ordinality x (t, o)
$f$;
-- a draft of baskets named by their tags: its receipt id and revision, or what refused it
create or replace function pg_temp.draft(p_req int, p_tags int[]) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.counter_receipt_draft_v1(%L, %L, null, null, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req),
    format('{"source_ref": "p-%s", "lines": [{"item_id": "%s", "quantity": "%s", "supply": "goods", "units": [%s]}]}',
      p_req, pg_temp.u(303), cardinality(p_tags), pg_temp.units(p_tags))))
$f$;
create or replace function pg_temp.finalize(p_req int, p_draft text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.counter_receipt_finalize_v1(%L, %L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req),
    p_draft::jsonb ->> 'receipt_id', (p_draft::jsonb ->> 'revision')::int, format('[{"kind": "cash", "amount_minor": %s}]', p_draft::jsonb #>> '{totals,gross_minor}')))
$f$;
-- a sale of baskets, paid in cash: its receipt id, or what refused it
create or replace function pg_temp.sale(p_req int, p_tags int[]) returns text language plpgsql as $f$
declare v_draft text; v_out text;
begin
  v_draft := pg_temp.draft(p_req, p_tags);
  if v_draft not like '{%' then return 'draft ' || v_draft; end if;
  v_out := pg_temp.finalize(p_req + 1, v_draft);
  if v_out not like '{%' then return 'finalize ' || v_out; end if;
  return v_draft::jsonb ->> 'receipt_id';
end
$f$;
-- a correction crediting p_qty of the receipt's line: the correction's id
create or replace function pg_temp.credit(p_req int, p_receipt uuid, p_qty text) returns uuid language sql as $f$
  select (pg_temp.run_as(pg_temp.u(1), format('select public.counter_receipt_correct_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req), p_receipt,
    format('{"lines": [{"corrects_line_id": "%s", "quantity": "%s"}]}',
      (select id from public.counter_receipt_lines where receipt_id = p_receipt and line_no = 1), p_qty)))::jsonb ->> 'receipt_id')::uuid
$f$;
-- the goods of a correction's line taken back, naming pieces (null: none named): the movements, or the refusal's code and detail
create or replace function pg_temp.take_back(p_req int, p_correction uuid, p_qty text, p_tags int[]) returns text language sql as $f$
  select case when v like '{%' then 'returned ' || (v::jsonb ->> 'movements') else v end
    from (select pg_temp.run_as(pg_temp.u(1), format('select public.counter_goods_return_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req),
      p_correction, format('[{"corrects_line_id": "%s", "quantity": "%s"%s}]',
        (select id from public.counter_receipt_lines where receipt_id = p_correction and line_no = 1), p_qty,
        case when p_tags is null then '' else format(', "units": [%s]', pg_temp.units(p_tags)) end))) v) x
$f$;
-- the same, naming one piece by its id (p_id: the text sent as piece_id)
create or replace function pg_temp.take_back_id(p_req int, p_correction uuid, p_id text) returns text language sql as $f$
  select case when v like '{%' then 'returned ' || (v::jsonb ->> 'movements') else v end
    from (select pg_temp.run_as(pg_temp.u(1), format('select public.counter_goods_return_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req),
      p_correction, format('[{"corrects_line_id": "%s", "quantity": "1", "units": [{"piece_id": "%s"}]}]',
        (select id from public.counter_receipt_lines where receipt_id = p_correction and line_no = 1), p_id))) v) x
$f$;
create or replace function pg_temp.piece_id(n int) returns text language sql stable as $f$
  select piece_id::text from public.stock_tags where workspace_id = pg_temp.u(101) and code = pg_temp.tag(n) and state = 'active'
$f$;
-- where a piece is and in which state
create or replace function pg_temp.piece(n int) returns text language sql as $f$
  select u.state || '@' || l.kind from public.stock_tagged_units u join public.stock_locations l on l.id = u.location_id
   where u.id = (select piece_id from public.stock_tags where workspace_id = pg_temp.u(101) and code = pg_temp.tag(n) and state = 'active')
$f$;
create or replace function pg_temp.rec(p_key text) returns uuid language sql stable as $f$
  select case when current_setting(p_key, true) ~ '^[0-9a-f-]{36}$' then current_setting(p_key, true)::uuid end
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'pieces-back-1@deskilo.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Pieces back', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "stockManagement": true, "stockLots": true, "stockTags": true, "stockReturns": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key) values (pg_temp.u(801), pg_temp.u(101), 'Standard', 20, 'S', true, 'standard');
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'counter.fiscal_obligation', '"none"'::jsonb);
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable, tag_mode) values
  (pg_temp.u(303), pg_temp.u(101), 'Gift basket', 1000, true, 'piece', 'serial', true, 'per_unit');

select ok(pg_temp.run_as(pg_temp.u(1), format('select public.stock_move_v1(%L, %L, %L::jsonb, ''receipt'')::text', pg_temp.u(101), pg_temp.u(900),
  format('[{"item_id": "%s", "quantity": "5", "from": "%s", "to": "%s", "units": [%s], "new_lot": {"code": "GB-1", "total_cost_minor": 2500}}]',
    pg_temp.u(303), pg_temp.place('supplier'), pg_temp.place('MAIN'), pg_temp.units(array[1, 2, 3, 4, 5])))) like '{%',
  'fixture: five gift baskets, each with its tag, are received at MAIN');

-- the sale
do $d$ begin perform set_config('r.a', pg_temp.sale(1000, array[1, 2]), false); end $d$;
select is(pg_temp.piece(1) || ' ' || pg_temp.piece(2) || ' ' || pg_temp.piece(3), 'sold@customer sold@customer in_stock@warehouse',
  'two baskets sold by their tags leave stock as sold, the third stays: ' || current_setting('r.a'));
select is(left(pg_temp.sale(1010, array[1]), 18), 'finalize ERR DKG26', 'a basket already sold is not sold again');
-- two tills ring up the same basket; the first to finalize sells it
do $d$ begin
  perform set_config('r.d1', pg_temp.draft(1020, array[3]), false);
  perform set_config('r.d2', pg_temp.draft(1030, array[3]), false);
end $d$;
select is(left(pg_temp.finalize(1021, current_setting('r.d1')), 1) || ' ' || left(pg_temp.finalize(1031, current_setting('r.d2')), 9) || ' ' || pg_temp.piece(3),
  '{ ERR DKG26 sold@customer', 'two tills with the same basket: one sale, the other refused');

-- the counter's return of a correction names its pieces
do $d$ begin perform set_config('r.c1', pg_temp.credit(1100, pg_temp.rec('r.a'), '1')::text, false); end $d$;
select is(pg_temp.take_back(1110, pg_temp.rec('r.c1'), '1', array[4]),
  format('ERR DKL08 {"tag": "%s", "line": 1, "reason": "piece"}', pg_temp.tag(4)), 'a basket that was never sold is not taken back');
select is(pg_temp.take_back(1111, pg_temp.rec('r.c1'), '1', array[3]),
  format('ERR DKL08 {"tag": "%s", "line": 1, "reason": "piece"}', pg_temp.tag(3)), 'a basket another receipt sold is not taken back on this one');
select is(pg_temp.take_back(1112, pg_temp.rec('r.c1'), '1', array[1, 2]),
  'ERR DKL08 {"line": 1, "named": 2, "reason": "piece", "quantity": "1"}', 'as many baskets are named as come back');
select is(left(pg_temp.take_back(1113, pg_temp.rec('r.c1'), '1', null), 9), 'ERR DKG25', 'a basket comes back by its tag only');
select is(pg_temp.take_back(1114, pg_temp.rec('r.c1'), '1', array[1]) || ' ' || pg_temp.piece(1) || ' ' || pg_temp.piece(2),
  'returned 1 in_stock@warehouse sold@customer', 'the basket named comes back into stock, and only it');
select is(pg_temp.take_back(1114, pg_temp.rec('r.c1'), '1', array[1]), 'returned 1', 'the same request answers the same');
-- the basket back is sold again: it is at the customer by the new sale, not by the first
do $d$ begin perform set_config('r.b', pg_temp.sale(1300, array[1]), false); end $d$;
select is(pg_temp.piece(1), 'sold@customer', 'a basket that came back is sold again: ' || current_setting('r.b'));
do $d$ begin perform set_config('r.c2', pg_temp.credit(1200, pg_temp.rec('r.a'), '1')::text, false); end $d$;
select is(pg_temp.take_back(1210, pg_temp.rec('r.c2'), '1', array[1]),
  format('ERR DKL08 {"tag": "%s", "line": 1, "reason": "piece"}', pg_temp.tag(1)), 'a basket back once, and sold again, is not taken back on the first sale');
select is(pg_temp.take_back_id(1212, pg_temp.rec('r.c2'), 'not-a-piece'),
  'ERR DKL08 {"tag": "not-a-piece", "line": 1, "reason": "piece"}', 'a piece named by an id that is no id is refused, never cast');
select is(pg_temp.take_back_id(1211, pg_temp.rec('r.c2'), pg_temp.piece_id(2)) || ' ' || pg_temp.piece(2), 'returned 1 in_stock@warehouse',
  'the other basket of the first sale comes back on the next correction, named by its id');

select * from finish();
rollback;
