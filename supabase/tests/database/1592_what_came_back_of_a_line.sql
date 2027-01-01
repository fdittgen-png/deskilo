-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The receipts say of a corrected line how much of its goods was taken back already, in the unit of the line: pieces, boxes of six, and
-- a menu made of three cups and a quarter of milk. Who may not see the stock is told nothing and gets no error. Rolled back.
begin;
select plan(13);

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
    set constraints all immediate;
    set constraints all deferred;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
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
create or replace function pg_temp.take_back(p_req int, p_correction uuid, p_qty text) returns text language sql as $f$
  select split_part(pg_temp.run_as(pg_temp.u(1), format('select public.counter_goods_return_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req),
    p_correction, format('[{"corrects_line_id": "%s", "quantity": "%s"}]',
      (select id from public.counter_receipt_lines where receipt_id = p_correction and line_no = 1), p_qty))), ' (', 1)
$f$;
-- a correction that credits a quantity of the receipt's one line; its id
create or replace function pg_temp.credit(p_req int, p_receipt uuid, p_qty text) returns uuid language sql as $f$
  select (pg_temp.run_as(pg_temp.u(1), format('select public.counter_receipt_correct_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req), p_receipt,
    format('{"lines": [{"corrects_line_id": "%s", "quantity": "%s"}]}',
      (select id from public.counter_receipt_lines where receipt_id = p_receipt and line_no = 1), p_qty)))::jsonb ->> 'receipt_id')::uuid
$f$;
-- what a person is told of the corrections named: the quantities by the order of the corrections, or the refusal
create or replace function pg_temp.told(p_person int, p_ids uuid[]) returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.run_as(pg_temp.u(p_person), format('select public.counter_goods_taken_back_v1(%L, %L::uuid[])::text', pg_temp.u(101), p_ids));
  if v not like '[%' then return split_part(v, ' (', 1); end if;
  return coalesce((select string_agg(x ->> 'quantity', ',' order by array_position(p_ids, l.receipt_id))
                     from jsonb_array_elements(v::jsonb) x join public.counter_receipt_lines l on l.id = (x ->> 'line_id')::uuid), 'nothing');
end
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'taken-back-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 4) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Taken back', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "stockManagement": true, "stockReturns": true, "stockTakeOut": true, "stockRecipes": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key) values (pg_temp.u(801), pg_temp.u(101), 'Standard', 20, 'S', true, 'standard');
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'counter.fiscal_obligation', '"none"'::jsonb);
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(301), pg_temp.u(101), 'Mug', 500, true, 'piece', 'none', true),
  (pg_temp.u(302), pg_temp.u(101), 'Rice', 100, true, 'piece', 'none', true),
  (pg_temp.u(303), pg_temp.u(101), 'Menu', 1500, true, 'piece', 'none', true),
  (pg_temp.u(304), pg_temp.u(101), 'Milk', 100, true, 'kg', 'none', true);
insert into public.item_units (workspace_id, item_id, unit, factor_num, factor_den) values (pg_temp.u(101), pg_temp.u(302), 'box', 6, 1);
insert into public.item_compositions (id, workspace_id, item_id, revision, valid_from) values (pg_temp.u(601), pg_temp.u(101), pg_temp.u(303), 1, date '2020-01-01');
insert into public.item_composition_parts (workspace_id, composition_id, position, component_item_id, quantity, unit, waste_percent) values
  (pg_temp.u(101), pg_temp.u(601), 0, pg_temp.u(301), 3, 'piece', 0),
  (pg_temp.u(101), pg_temp.u(601), 1, pg_temp.u(304), 0.25, 'kg', 0);
select ok(pg_temp.run_as(pg_temp.u(1), format('select public.stock_move_v1(%L, %L, %L::jsonb, ''receipt'')::text', pg_temp.u(101), pg_temp.u(900), jsonb_build_array(
  jsonb_build_object('item_id', pg_temp.u(301), 'quantity', '40', 'from', pg_temp.place('supplier'), 'to', pg_temp.place('MAIN')),
  jsonb_build_object('item_id', pg_temp.u(302), 'quantity', '60', 'from', pg_temp.place('supplier'), 'to', pg_temp.place('MAIN')),
  jsonb_build_object('item_id', pg_temp.u(304), 'quantity', '10', 'from', pg_temp.place('supplier'), 'to', pg_temp.place('MAIN'))))) like '{%',
  'fixture: mugs, rice and milk are received');

-- three of each are sold and credited
do $d$ begin
  perform set_config('r.mugs', pg_temp.credit(1011, pg_temp.sale(1001, 301, '3')::uuid, '3')::text, false);
  perform set_config('r.boxes', pg_temp.credit(2011, pg_temp.sale(2001, 302, '3', ', "unit": {"code": "box", "label": "box", "un_ece_code": "BX"}')::uuid, '3')::text, false);
  perform set_config('r.menus', pg_temp.credit(3011, pg_temp.sale(3001, 303, '3')::uuid, '3')::text, false);
end $d$;
create or replace function pg_temp.all_three() returns uuid[] language sql stable as $f$
  select array[pg_temp.rec('r.mugs'), pg_temp.rec('r.boxes'), pg_temp.rec('r.menus')]
$f$;
select is(pg_temp.told(1, pg_temp.all_three()), 'nothing', 'before anything came back nothing is named');
select ok(pg_temp.take_back(1021, pg_temp.rec('r.mugs'), '1') like '{%', 'one of three mugs is taken back');
select is(pg_temp.told(1, pg_temp.all_three()), '1', 'the receipt is told one, so that it offers two');
select ok(pg_temp.take_back(2021, pg_temp.rec('r.boxes'), '1') like '{%', 'one of three boxes is taken back, which are six pieces of the stock');
select ok(pg_temp.take_back(3021, pg_temp.rec('r.menus'), '1') like '{%', 'one of three menus is taken back, which are three mugs and a quarter of milk');
select is(pg_temp.told(1, pg_temp.all_three()), '1,1,1', 'each is counted in the unit of its line: one mug, one box, one menu');
do $d$ begin perform pg_temp.take_back(2022, pg_temp.rec('r.boxes'), '1.5'); perform pg_temp.take_back(3022, pg_temp.rec('r.menus'), '2'); end $d$;
select is(pg_temp.told(1, pg_temp.all_three()), '1,2.5,3', 'several returns of one line are added up');
select is(pg_temp.take_back(2023, pg_temp.rec('r.boxes'), '1'), 'ERR DKL08 {"left": "0.5", "line": 1, "reason": "return_beyond"}',
  'and what is left by it is what the server refuses by');

-- who may see what
select is(pg_temp.told(2, pg_temp.all_three()), 'ERR DKN01', 'somebody who may not read the receipts is refused');
update public.workspaces set role_permissions = '{"member": ["issueInvoices"]}' where id = pg_temp.u(101);
select is(pg_temp.told(2, pg_temp.all_three()), 'nothing', 'somebody who reads the receipts and not the stock is told nothing, without an error');
update public.workspaces set role_permissions = '{"member": ["issueInvoices", "viewStock"]}' where id = pg_temp.u(101);
select is(pg_temp.told(2, pg_temp.all_three()), '1,2.5,3', 'somebody who reads both is told');
select is(pg_temp.told(4, pg_temp.all_three()), 'ERR DKN01', 'a stranger to the business is refused');

select * from finish();
rollback;
