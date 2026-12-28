-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4519 (1004): what a till board reads under a cashier's lease, with the lease's till: the till's published layout and
-- the sellable items its keys name, or the first sellable items without one; #4543 (1024): a layout with nothing to sell
-- (no item key and no category key) reads as no layout; the till's newest open draft, never another
-- till's; nothing for a member who may not sell. Rolled back.
begin;
select plan(20);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.run_as(p_user uuid, p_sql text, p_delegated boolean default false)
returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims',
    (jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')
     || case when p_delegated then '{"client_id": "assistant"}'::jsonb else '{}'::jsonb end)::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || d, '');
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
create or replace function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k else p end
$f$;
create or replace function pg_temp.sqlstate_of(p_sql text) returns text language plpgsql as $f$
begin execute p_sql; return 'none'; exception when others then return sqlstate; end
$f$;
create or replace function pg_temp.till(p_user int, p_req int, p_till uuid, p_name text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_till_save_v1(%L, %L, %L, %L, null, true)::text', pg_temp.u(101), pg_temp.u(p_req), p_till, p_name))
$f$;
create or replace function pg_temp.sopen(p_user int, p_req int, p_till uuid, p_float bigint, p_den text default null) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_session_open_v1(%L, %L, %L, %s, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req), p_till, p_float, p_den))
$f$;
create or replace function pg_temp.entry(p_user int, p_req int, p_session uuid, p_kind text, p_amount bigint, p_reason text, p_doc uuid default null) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_cash_entry_v1(%L, %L, %L, %L, %s, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req), p_session, p_kind, p_amount, p_reason, p_doc))
$f$;
create or replace function pg_temp.sexp(p_user int, p_session uuid, p_delegated boolean default false) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_session_expected_v1(%L, %L)::text', pg_temp.u(101), p_session), p_delegated)
$f$;
create or replace function pg_temp.sclose(p_user int, p_req int, p_session uuid, p_counted bigint, p_reason text default null, p_banked bigint default 0, p_den text default null) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_session_close_v1(%L, %L, %L, %s, %L::jsonb, %L, %s)::text', pg_temp.u(101), pg_temp.u(p_req), p_session, p_counted, p_den, p_reason, p_banked))
$f$;
create or replace function pg_temp.dayclose(p_user int, p_req int, p_date date, p_delegated boolean default false) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_day_close_v1(%L, %L, null, %L)::text', pg_temp.u(101), pg_temp.u(p_req), p_date), p_delegated)
$f$;
create or replace function pg_temp.draft(p_user int, p_req int, p_till uuid, p_body text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_receipt_draft_v1(%L, %L, null, null, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req),
    (p_body::jsonb || jsonb_build_object('till_id', p_till))::text))
$f$;
create or replace function pg_temp.fin(p_user int, p_req int, p_receipt uuid, p_rev int, p_tenders text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_receipt_finalize_v1(%L, %L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req), p_receipt, p_rev, p_tenders))
$f$;
create or replace function pg_temp.sale(p_user int, p_req int, p_till uuid, p_ref text, p_price text, p_cents bigint) returns text language sql as $f$
  select pg_temp.fin(p_user, p_req + 1, pg_temp.f(pg_temp.draft(p_user, p_req, p_till, format('{"source_ref": "%s", "lines": [{"description": "Item", "quantity": "1", "unit_price": "%s", "supply": "general", "unit": {"code": "unit", "label": "unit", "un_ece_code": "C62"}}]}', p_ref, p_price)), 'receipt_id')::uuid, 1, format('[{"kind": "cash", "amount_minor": %s}]', p_cents))
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'breads-' || n || '@deskilo.test', '', now(), now(), now() from generate_series(1, 4) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Till FR', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "counterEmbeddedTerminal": true, "counterTillLayout": true}',
   '{"member": ["issueInvoices"], "admin": ["issueInvoices", "viewFinances", "recordOutgoingPayments"]}'),
  (pg_temp.u(105), 'Till other', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(4), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, true, 'active'),
  (pg_temp.u(205), pg_temp.u(105), pg_temp.u(4), true, true, 'active');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key)
values (pg_temp.u(801), pg_temp.u(101), 'Standard', 20, 'S', true, 'standard');
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'counter.fiscal_obligation', '"none"'::jsonb);

create or replace function pg_temp.cat(p_user int, p_till uuid) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_board_catalogue_v1(%L, %L, 8)::text', pg_temp.u(101), p_till))
$f$;
create or replace function pg_temp.roll(p_user int, p_till uuid) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select coalesce(public.counter_board_open_draft_v1(%L, %L)::text, ''none'')', pg_temp.u(101), p_till))
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

select set_config('t.a', pg_temp.f(pg_temp.till(1, 62001, null, 'Till A'), 'till_id'), false);
select set_config('t.b', pg_temp.f(pg_temp.till(1, 62002, null, 'Till B'), 'till_id'), false);
select set_config('t.c', pg_temp.f(pg_temp.till(1, 62005, null, 'Till C'), 'till_id'), false);
select set_config('t.d', pg_temp.f(pg_temp.till(1, 62006, null, 'Till D'), 'till_id'), false);
insert into public.services (id, workspace_id, name, price_cents, active, sellable, sort_order) values
  (pg_temp.u(901), pg_temp.u(101), 'Bread', 250, true, true, 1),
  (pg_temp.u(902), pg_temp.u(101), 'Croissant', 120, true, true, 2),
  (pg_temp.u(903), pg_temp.u(101), 'Old cake', 300, true, false, 3);
insert into public.till_layouts (workspace_id, till_id, name, status, layout) values
  (pg_temp.u(101), current_setting('t.a')::uuid, 'Front', 'published', jsonb_build_object('pages', jsonb_build_array(jsonb_build_object('grids',
    jsonb_build_object('tablet', jsonb_build_object('cells', jsonb_build_array(
      jsonb_build_object('kind', 'item_key', 'row', 0, 'col', 0, 'params', jsonb_build_object('item_id', pg_temp.u(902))),
      jsonb_build_object('kind', 'item_key', 'row', 0, 'col', 1, 'params', jsonb_build_object('item_id', pg_temp.u(903))))))))));
-- till C's layout holds the basket and the payment keys only; till D's a category key
insert into public.till_layouts (workspace_id, till_id, name, status, layout) values
  (pg_temp.u(101), current_setting('t.c')::uuid, 'Pay only', 'published', jsonb_build_object('pages', jsonb_build_array(jsonb_build_object('grids',
    jsonb_build_object('tablet', jsonb_build_object('cells', jsonb_build_array(
      jsonb_build_object('kind', 'basket', 'row', 0, 'col', 0),
      jsonb_build_object('kind', 'function_key', 'row', 2, 'col', 0, 'params', jsonb_build_object('function', 'pay_cash'))))))))),
  (pg_temp.u(101), current_setting('t.d')::uuid, 'Pages', 'published', jsonb_build_object('pages', jsonb_build_array(jsonb_build_object('grids',
    jsonb_build_object('tablet', jsonb_build_object('cells', jsonb_build_array(
      jsonb_build_object('kind', 'category_key', 'row', 0, 'col', 0, 'params', jsonb_build_object('page', 0, 'label', 'Drinks')))))))));
select pg_temp.sopen(1, 62003, current_setting('t.a')::uuid, 0);
select pg_temp.sopen(1, 62004, current_setting('t.b')::uuid, 0);
select set_config('t.rb', pg_temp.f(pg_temp.draft(1, 62010, current_setting('t.b')::uuid, '{"lines": [{"description": "Item", "quantity": "1", "unit_price": "3.00", "supply": "general", "unit": {"code": "unit", "label": "unit", "un_ece_code": "C62"}}]}'), 'receipt_id'), false);

-- the catalogue
select is((select array_agg(x ->> 'name' order by x ->> 'name') from jsonb_array_elements(pg_temp.cat(2, current_setting('t.a')::uuid)::jsonb -> 'items') x),
  array['Croissant'], 'till A''s board reads the sellable items its layout''s keys name');
select ok(pg_temp.cat(2, current_setting('t.a')::uuid)::jsonb -> 'layout' ? 'pages', 'with the published layout');
select is((select array_agg(x ->> 'name' order by x ->> 'name') from jsonb_array_elements(pg_temp.cat(2, current_setting('t.b')::uuid)::jsonb -> 'items') x),
  array['Bread', 'Croissant'], 'till B, without a layout, reads the sellable items by their order');
select is(pg_temp.cat(2, current_setting('t.b')::uuid)::jsonb -> 'layout', 'null'::jsonb, 'and no layout');
select is((select array_agg(x ->> 'name' order by x ->> 'name') from jsonb_array_elements(pg_temp.cat(2, current_setting('t.c')::uuid)::jsonb -> 'items') x),
  array['Bread', 'Croissant'], 'till C, whose layout sells nothing, reads the sellable items as a till without a layout');
select is(pg_temp.cat(2, current_setting('t.c')::uuid)::jsonb -> 'layout', 'null'::jsonb, 'and no layout');
select is(pg_temp.cat(2, current_setting('t.d')::uuid)::jsonb -> 'layout', 'null'::jsonb, 'a layout whose category key opens no item is no layout for the board');
select is((select array_agg(x ->> 'name' order by x ->> 'name') from jsonb_array_elements(pg_temp.cat(2, current_setting('t.d')::uuid)::jsonb -> 'items') x),
  array['Bread', 'Croissant'], 'and the keys made from the items stand');
-- till D's start page opens a page with the item [p_item] at the size [p_size]; the start page is laid out for the tablet
create or replace function pg_temp.opens(p_size text, p_item int) returns boolean language plpgsql as $f$
begin
  update public.till_layouts set layout = jsonb_build_object('pages', jsonb_build_array(
    jsonb_build_object('grids', jsonb_build_object('tablet', jsonb_build_object('cells', jsonb_build_array(
      jsonb_build_object('kind', 'category_key', 'row', 0, 'col', 0, 'params', jsonb_build_object('page', 1, 'label', 'Drinks')))))),
    jsonb_build_object('grids', jsonb_build_object('tablet', jsonb_build_object('cells', '[]'::jsonb)) || jsonb_build_object(p_size, jsonb_build_object('cells', jsonb_build_array(
      jsonb_build_object('kind', 'item_key', 'row', 0, 'col', 0, 'params', jsonb_build_object('item_id', pg_temp.u(p_item)))))))))
   where till_id = current_setting('t.d')::uuid;
  return pg_temp.cat(2, current_setting('t.d')::uuid)::jsonb -> 'layout' ? 'pages';
end
$f$;
select ok(pg_temp.opens('tablet', 901), 'a category key that opens a page with an item keeps the layout');
select ok(not pg_temp.opens('desk', 901), 'an item on a grid the board does not show does not count');
select ok(not pg_temp.opens('tablet', 903), 'nor does an item off sale');
insert into public.services (id, workspace_id, name, price_cents, active, sellable, sort_order) values
  (pg_temp.u(904), pg_temp.u(101), 'Tap water', 0, true, true, 4),
  (pg_temp.u(905), pg_temp.u(101), 'Old leaflet', 0, true, false, 5);
select ok(pg_temp.opens('tablet', 904), 'an item on sale free of charge counts');
select ok(not pg_temp.opens('tablet', 905), 'an item off sale without a price does not');
delete from public.services where id in (pg_temp.u(904), pg_temp.u(905));
insert into public.item_variants (workspace_id, item_id, canonical) values (pg_temp.u(101), pg_temp.u(901), 'size:m');
select ok(not pg_temp.opens('tablet', 901), 'nor one with sizes');
select is((select array_agg(x ->> 'name' order by x ->> 'name') from jsonb_array_elements(pg_temp.cat(2, current_setting('t.b')::uuid)::jsonb -> 'items') x),
  array['Croissant'], 'an item with sizes is not handed to a board');
select is(left(pg_temp.cat(2, pg_temp.u(999)), 9), 'ERR DKL02', 'a till that is not the business''s reads nothing');
select is(left(pg_temp.cat(4, current_setting('t.a')::uuid), 9), 'ERR DKN01', 'nor does someone of another business');

-- the roll
select is(pg_temp.roll(2, current_setting('t.b')::uuid)::jsonb ->> 'id', current_setting('t.rb'), 'till B''s board reads its open draft');
select is(pg_temp.roll(2, current_setting('t.a')::uuid), 'none', 'till A''s board does not read till B''s draft');
select is((pg_temp.roll(2, current_setting('t.b')::uuid)::jsonb -> 'lines' -> 0 ->> 'label'), 'Item', 'with its lines');

select * from finish();
rollback;
