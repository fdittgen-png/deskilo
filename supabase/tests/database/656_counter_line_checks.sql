-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4185 (CS2, leaf 1; 1052): what a counter draft accepts from its lines and its customer, and who a cash tender names.
-- A line's variant is one of its own item's variants in this business: another item's, another business's, or a variant
-- on a line without an item is refused (DKL02 line_N_variant) with nothing written. A customer of another business is
-- refused (DKL02 financial_subject). A cash tender names the member who recorded it. Rolled back.
begin;
select plan(11);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.run_as(p_user uuid, p_sql text)
returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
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
create or replace function pg_temp.draft(p_req int, p_body text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.counter_receipt_draft_v1(%L, %L, %L, %L, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(p_req), null, null, p_body))
$f$;
create or replace function pg_temp.fin(p_req int, p_receipt uuid, p_rev int, p_tenders text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.counter_receipt_finalize_v1(%L, %L, %L, %L, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(p_req), p_receipt, p_rev, p_tenders))
$f$;
-- a line of [item] (a service of the business, its own price), with [variant] when given
create or replace function pg_temp.line(p_item int, p_variant int default null) returns text language sql as $f$
  select format('{"item_id": "%s", "quantity": "1", "supply": "general"%s}', pg_temp.u(p_item),
    case when p_variant is null then '' else format(', "variant_id": "%s"', pg_temp.u(p_variant)) end)
$f$;
create or replace function pg_temp.rows() returns int language sql stable as $f$
  select count(*)::int from public.counter_receipts where workspace_id = pg_temp.u(101)
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'clinecheck-' || n || '@deskilo.test', '', now(), now(), now() from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Counter checks', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered', '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true}', '{}'),
  (pg_temp.u(102), 'Counter elsewhere', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(2), 'vat_registered', '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(102), pg_temp.u(2), true, true, 'active');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key)
select pg_temp.u(800 + w), pg_temp.u(100 + w), 'Standard', 20, 'S', true, 'standard' from generate_series(1, 2) w;
insert into public.setting_values (scope, workspace_id, key, value)
select 'workspace', pg_temp.u(100 + w), 'counter.fiscal_obligation', '"none"'::jsonb from generate_series(1, 2) w;
insert into public.services (id, workspace_id, name, price_cents, active, stockable) values
  (pg_temp.u(301), pg_temp.u(101), 'Haircut', 1200, true, false),
  (pg_temp.u(302), pg_temp.u(101), 'Colour', 3000, true, false),
  (pg_temp.u(303), pg_temp.u(102), 'Haircut', 1500, true, false);
insert into public.item_variants (id, workspace_id, item_id, canonical) values
  (pg_temp.u(621), pg_temp.u(101), pg_temp.u(301), 'length:short'),
  (pg_temp.u(622), pg_temp.u(101), pg_temp.u(302), 'shade:dark'),
  (pg_temp.u(623), pg_temp.u(102), pg_temp.u(303), 'length:short');

-- ── a line's variant ──
select set_config('t.ok', pg_temp.draft(901, '{"lines": [' || pg_temp.line(301, 621) || ']}'), false);
select is((select variant_id from public.counter_receipt_lines where receipt_id = pg_temp.f(current_setting('t.ok'), 'receipt_id')::uuid),
  pg_temp.u(621), 'a variant of the line''s own item is taken, and kept on the line');
select is(pg_temp.draft(902, '{"lines": [' || pg_temp.line(301, 622) || ']}'), 'ERR DKL02 line_1_variant',
  'another item''s variant is refused, naming the line');
select is(pg_temp.draft(903, '{"lines": [' || pg_temp.line(301, 623) || ']}'), 'ERR DKL02 line_1_variant',
  'another business''s variant is refused the same way, never by a raw key error');
select is(pg_temp.draft(904, format('{"lines": [{"description": "Trim", "quantity": "1", "unit_price": "5.00", "supply": "general", "unit": {"code": "unit", "label": "unit", "un_ece_code": "C62"}, "variant_id": "%s"}]}', pg_temp.u(621))),
  'ERR DKL02 line_1_variant', 'a variant on a line without an item is refused');
select is(pg_temp.draft(905, '{"lines": [' || pg_temp.line(301, 621) || ', ' || pg_temp.line(302, 621) || ']}'), 'ERR DKL02 line_2_variant',
  'in a sale of two lines, the line whose variant is not its item''s is the one named');
select is(pg_temp.rows(), 1, 'a refused draft leaves no receipt');

-- ── the customer ──
select is(pg_temp.draft(906, format('{"financial_subject_id": "%s", "lines": [%s]}', pg_temp.u(202), pg_temp.line(301))), 'ERR DKL02 financial_subject',
  'a customer of another business is refused');
select is(pg_temp.f(pg_temp.draft(907, format('{"financial_subject_id": "%s", "lines": [%s]}', pg_temp.u(201), pg_temp.line(301))), 'state'), 'draft',
  'a member of this business is taken as the customer');
select is(pg_temp.rows(), 2, 'and only that draft was written');

-- ── a cash tender names who recorded it ──
select set_config('t.fin', pg_temp.fin(910, pg_temp.f(current_setting('t.ok'), 'receipt_id')::uuid, 1, '[{"kind": "cash", "amount_minor": 1200}]'), false);
select is((pg_temp.f(current_setting('t.fin'), 'number') is not null)::text, 'true', 'the sale with its variant is finalized for cash, numbered');
select is((select recorded_by_member_id from public.counter_tenders where receipt_id = pg_temp.f(current_setting('t.ok'), 'receipt_id')::uuid and kind = 'cash'),
  pg_temp.u(201), 'the cash tender names the member who recorded it');

select * from finish();
rollback;
