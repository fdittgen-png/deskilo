-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4537 (1022): one list of reasons serves the till's cash, a changed price and a stock count's difference. A business
-- has the built-in reasons of each use; a reason is saved for the new uses; a changed price may name an active reason
-- of its use beside its words, and its name stands for words not typed; a reason of another use, an archived one or
-- one the business has not is refused; a code on a line whose price did not change is not kept. A stock count takes an
-- active reason of its use, where count reasons are on, set once, whatever door writes it. Rolled back.
begin;
select plan(17);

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
create or replace function pg_temp.err(p_sql text) returns text language plpgsql as $f$
declare d text;
begin
  execute p_sql;
  return 'ok';
exception when others then
  get stacked diagnostics d = pg_exception_detail;
  return 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
end
$f$;
create or replace function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k else p end
$f$;
-- the owner drafts a sale of one croissant with [p_extra] on its line
create or replace function pg_temp.sell(p_req int, p_extra text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.counter_receipt_draft_v1(%L, %L, null, null, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(p_req), format('{"till_id": "%s", "lines": [{"item_id": "%s", "quantity": "1"%s}]}', pg_temp.u(401), pg_temp.u(301), p_extra)))
$f$;
create or replace function pg_temp.line(p text) returns jsonb language sql stable as $f$
  select l.frozen -> 'input' from public.counter_receipt_lines l where l.receipt_id = pg_temp.f(p, 'receipt_id')::uuid
$f$;
-- [p_user] records a count of [p_obs] mugs at the main place with the reason [p_code]
create or replace function pg_temp.count(p_user int, p_req int, p_count int, p_obs text, p_code text, p_ws int default 101) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.stock_count_record_with_reason_v1(%L, %L, %L, %L::jsonb, %L, %L, %L)::text',
    pg_temp.u(p_ws), pg_temp.u(p_req), pg_temp.u(p_count),
    jsonb_build_object('item_id', pg_temp.u(case when p_ws = 101 then 302 else 303 end),
                       'location_id', (select id from public.stock_locations where workspace_id = pg_temp.u(p_ws) and code = 'MAIN')),
    p_obs, 'shelf count', p_code))
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'rcodes-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags) values
  (pg_temp.u(101), 'Reasons A', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "counterCashReasons": true, "stockManagement": true, "stockCounts": true, "stockCountReasons": true}'),
  (pg_temp.u(102), 'Reasons B', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "stockManagement": true, "stockCounts": true, "stockCountReasons": false}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(102), pg_temp.u(1), true, true, 'active');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key) values
  (pg_temp.u(801), pg_temp.u(101), 'Standard', 20, 'S', true, 'standard');
insert into public.setting_values (scope, workspace_id, key, value) values
  ('workspace', pg_temp.u(101), 'counter.fiscal_obligation', '"none"'::jsonb);
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(301), pg_temp.u(101), 'Croissant', 500, true, 'piece', 'none', false),
  (pg_temp.u(302), pg_temp.u(101), 'Mugs', 300, true, 'piece', 'none', true),
  (pg_temp.u(303), pg_temp.u(102), 'Mugs', 300, true, 'piece', 'none', true);
-- a till with its session open: a sale needs one where till sessions are on
insert into public.counter_tills (id, workspace_id, name, active) values (pg_temp.u(401), pg_temp.u(101), 'Front', true);
insert into public.counter_till_sessions (id, workspace_id, till_id, float_minor) values (pg_temp.u(601), pg_temp.u(101), pg_temp.u(401), 10000);

-- ── the list ──
select is((select string_agg(code, ',' order by sort_order) from public.counter_cash_reasons
            where workspace_id = pg_temp.u(101) and 'price_override' = any (processes)), 'other,goodwill,damaged',
  'a new business has the built-in reasons of a changed price');
select is((select string_agg(code, ',' order by sort_order) from public.counter_cash_reasons
            where workspace_id = pg_temp.u(101) and 'stock_count_difference' = any (processes)), 'counting_error,other',
  'and of a stock count''s difference');
select is(pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_cash_reason_save_v1(%L, null, ''Short date'', ''{price_override}''::text[], null, null)::text',
  pg_temp.u(101))), 'code'), 'short_date', 'a reason of the business is saved for a changed price');
select is(pg_temp.run_as(pg_temp.u(1), format('select public.counter_cash_reason_save_v1(%L, null, ''Theft'', ''{shoplifting}''::text[], null, null)::text',
  pg_temp.u(101))), 'ERR DKL13 {"reason": "reason_process"}', 'a use the list does not know is refused');

-- ── a changed price ──
select set_config('t.a', pg_temp.sell(901, ', "unit_price": "4", "price_reason": "end of day", "price_reason_code": "short_date"'), false);
select is(pg_temp.line(current_setting('t.a')) ->> 'price_reason_code', 'short_date', 'a changed price keeps its coded reason');
select is(pg_temp.line(current_setting('t.a')) ->> 'price_reason', 'end of day', 'beside its words');
select set_config('t.b', pg_temp.sell(902, ', "unit_price": "4", "price_reason_code": "short_date"'), false);
select is(pg_temp.line(current_setting('t.b')) ->> 'price_reason', 'Short date', 'a code alone gives the reason''s name as its words');
select is(pg_temp.sell(903, ', "unit_price": "4", "price_reason": "x", "price_reason_code": "change"'), 'ERR DKL13 {"reason": "reason_unknown"}',
  'a reason of another use is refused');
select is(pg_temp.sell(904, ', "unit_price": "4", "price_reason": "x", "price_reason_code": "nope"'), 'ERR DKL13 {"reason": "reason_unknown"}',
  'a reason the business has not is refused');
select pg_temp.run_as(pg_temp.u(1), format('select public.counter_cash_reason_save_v1(%L, ''short_date'', ''Short date'', ''{price_override}''::text[], null, true)::text', pg_temp.u(101)));
select is(pg_temp.sell(905, ', "unit_price": "4", "price_reason": "x", "price_reason_code": "short_date"'), 'ERR DKL13 {"reason": "reason_unknown"}',
  'an archived reason is refused');
select set_config('t.c', pg_temp.sell(906, ', "price_reason_code": "goodwill"'), false);
select is(pg_temp.line(current_setting('t.c')) ? 'price_reason_code', false, 'a code on a line at the item''s price is not kept');

-- ── a stock count's difference ──
select is(pg_temp.f(pg_temp.count(1, 911, 701, '3', 'counting_error'), 'reason_code'), 'counting_error', 'a count takes a reason of its use');
select is((select reason_code || ' / ' || reason from public.stock_counts where count_id = pg_temp.u(701)), 'counting_error / shelf count',
  'and keeps it beside its words');
select is(pg_temp.count(1, 912, 702, '3', 'goodwill'), 'ERR DKL13 {"reason": "reason_unknown"}', 'a reason of another use is refused');
select is(pg_temp.count(1, 913, 703, '3', 'counting_error', 102), 'ERR DKG01', 'where count reasons are off, a count takes no code');
select is(pg_temp.err(format('update public.stock_counts set reason_code = ''other'' where count_id = %L', pg_temp.u(701))),
  'ERR DKG08', 'a count''s reason is set once, whatever door writes it');
select pg_temp.count(1, 914, 704, '4', null);
select is(pg_temp.err(format('update public.stock_counts set reason_code = ''nope'' where count_id = %L', pg_temp.u(704))),
  'ERR DKL13 {"reason": "reason_unknown"}', 'a direct write of a reason the business has not is refused');

select * from finish();
rollback;
