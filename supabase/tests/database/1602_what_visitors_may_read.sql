-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A visitor of a shown business opens a receipt with its correction and is told how much of the goods came back, as its owner is (#5937).
-- Without an answer the page goes on and offers goods to be taken back once more that are back already. Rolled back.
begin;
select no_plan();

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
create or replace function pg_temp.credit(p_req int, p_receipt uuid, p_qty text) returns uuid language sql as $f$
  select (pg_temp.run_as(pg_temp.u(1), format('select public.counter_receipt_correct_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req), p_receipt,
    format('{"lines": [{"corrects_line_id": "%s", "quantity": "%s"}]}',
      (select id from public.counter_receipt_lines where receipt_id = p_receipt and line_no = 1), p_qty)))::jsonb ->> 'receipt_id')::uuid
$f$;
-- one call of a visitor as the data service makes it: the header, the hook, then the statement; undone with the call
create function pg_temp.look_call_of(p_look text, p_method text, p_path text, p_sql text, p_keep boolean default false, p_address text default '203.0.113.7',
                                     p_claims jsonb default '{"role": "anon"}') returns text language plpgsql as $f$
declare v text; d text; m text;
begin
  begin
    perform set_config('request.headers', jsonb_strip_nulls(jsonb_build_object('x-deskilo-look', p_look, 'cf-connecting-ip', p_address))::text, true),
            set_config('request.method', p_method, true), set_config('request.path', p_path, true), set_config('request.jwt.claims', p_claims::text, true),
            set_config('role', p_claims ->> 'role', true);
    perform public.mcp_pre_request();
    execute p_sql into v;
    if p_keep then
      reset role;
    else
      raise exception using errcode = 'ZZ593', message = coalesce(v, '');
    end if;
  exception when others then
    get stacked diagnostics d = pg_exception_detail, m = message_text;
    v := case when sqlstate = 'ZZ593' then m
              when sqlstate = 'PGRST' then 'ERR ' || (m::jsonb ->> 'code') || ' ' || ((m::jsonb ->> 'details')::jsonb ->> 'reason') || ' ' || (d::jsonb ->> 'status')
              else 'ERR ' || sqlstate || coalesce(' ' || case when d like '{%' then d::jsonb ->> 'reason' end, '') end;
  end;
  perform set_config('request.headers', '', true), set_config('request.jwt.claims', '', true), set_config('request.path', '', true),
          set_config('request.method', '', true), set_config('deskilo.at_rest', '', true);
  return v;
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- person 1 owns the shop, 2 is a member of it, 3 runs the server, 4 owns a shop that is not shown
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'visited-' || n || '@town.example', '', now(), now(), now()
  from generate_series(1, 4) n;
insert into public.platform_admins (user_id) values (pg_temp.u(3));
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Visited', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "stockManagement": true, "stockReturns": true, "stockTakeOut": true}', '{}'),
  (pg_temp.u(102), 'Unseen', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(4), 'vat_registered', '{"invoicing": true, "counterReceipts": true, "stockManagement": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active'),
  (pg_temp.u(204), pg_temp.u(102), pg_temp.u(4), true, true, 'active');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key) values (pg_temp.u(801), pg_temp.u(101), 'Standard', 20, 'S', true, 'standard');
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'counter.fiscal_obligation', '"none"'::jsonb);
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values (pg_temp.u(301), pg_temp.u(101), 'Mug', 500, true, 'piece', 'none', true);

select ok(pg_temp.run_as(pg_temp.u(1), format('select public.stock_move_v1(%L, %L, %L::jsonb, ''receipt'')::text', pg_temp.u(101), pg_temp.u(900), jsonb_build_array(
  jsonb_build_object('item_id', pg_temp.u(301), 'quantity', '40', 'from', pg_temp.place('supplier'), 'to', pg_temp.place('MAIN'))))) like '{%', 'fixture: mugs are received');
do $d$ begin perform set_config('r.mugs', pg_temp.credit(1011, pg_temp.sale(1001, 301, '3')::uuid, '3')::text, false); end $d$;
select ok(pg_temp.take_back(1021, pg_temp.rec('r.mugs'), '1') like '{%', 'fixture: of three mugs sold and credited one came back');

-- the shop is put to rest and shown, and a visit begins
select is(pg_temp.run_as(pg_temp.u(3), $q$select public.operator_save_look_scenario_v1('{"format": "deskilo.scenario", "version": 1, "key": "valley", "country": "FR", "currency": "EUR",
  "language": "fr", "time_zone": "Europe/Paris", "first_day": "2027-01-01", "last_day": "2027-06-30", "name": {"en": "A valley"}, "about": {"en": "A shop."},
  "businesses": [{"name": "Visited", "about": {"en": "Sells mugs."}}]}'::jsonb) ->> 'key'$q$), 'valley', 'fixture: a scenario');
select is(pg_temp.run_as(pg_temp.u(3), format('select public.operator_rest_business_v1(%L, ''other'') ->> ''at_rest''', pg_temp.u(101))), 'true', 'fixture: the shop rests');
select is(pg_temp.run_as(pg_temp.u(3), format('select public.operator_show_business_v1(%L, ''valley'')::text', pg_temp.u(101))), '{"open": true, "shown": true}', 'fixture: and is shown');
do $d$ begin
  perform set_config('look.visit', pg_temp.look_call_of('door', 'POST', '/rpc/look_enter_v1', 'select public.look_enter_v1() ->> ''visit''', true), true);
end $d$;

-- what a visitor is told of the correction, with the eyes of the owner or of the member
create function pg_temp.visitor_told(p_sight text, p_shop int default 101) returns text language sql as $f$
  select pg_temp.look_call_of(pg_temp.u(101) || '/' || p_sight || '/' || current_setting('look.visit'), 'POST', '/rpc/counter_goods_taken_back_v1',
    format('select string_agg((x ->> ''line_id'' = %L)::text || '' '' || (x ->> ''quantity''), '', '') from jsonb_array_elements(public.counter_goods_taken_back_v1(%L, %L::uuid[])) x',
      (select id from public.counter_receipt_lines where receipt_id = pg_temp.rec('r.mugs') and line_no = 1), pg_temp.u(p_shop), array[pg_temp.rec('r.mugs')]))
$f$;
select is(pg_temp.visitor_told('owner'), 'true 1', 'with the eyes of the owner a visitor is told that one of the mugs is back');
select is(pg_temp.visitor_told('member'), 'ERR DKN01', 'with the eyes of a member who may not read the receipts they are refused, as the member is');
select is(pg_temp.visitor_told('owner', 102), 'ERR DKN01', 'and of a shop that is not shown nobody is told anything');

select * from finish();
rollback;
