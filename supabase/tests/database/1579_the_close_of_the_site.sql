-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5893: a German shop with two sites closes the day at each of them. The period its till export is written from says of
-- every record under which close its till session was counted and at which site its till stands; a correction and a refund
-- by card go with the receipt that was sold. What is not closed yet has no close. Rolled back.
begin;
select plan(7);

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
create or replace function pg_temp.sopen(p_user int, p_req int, p_till uuid, p_float bigint, p_den text default null) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_session_open_v1(%L, %L, %L, %s, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req), p_till, p_float, p_den))
$f$;
create or replace function pg_temp.entry(p_user int, p_req int, p_session uuid, p_kind text, p_amount bigint, p_reason text, p_doc uuid default null) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_cash_entry_v1(%L, %L, %L, %L, %s, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req), p_session, p_kind, p_amount, p_reason, p_doc))
$f$;
create or replace function pg_temp.sclose(p_user int, p_req int, p_session uuid, p_counted bigint, p_reason text default null, p_banked bigint default 0, p_den text default null) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_session_close_v1(%L, %L, %L, %s, %L::jsonb, %L, %s)::text', pg_temp.u(101), pg_temp.u(p_req), p_session, p_counted, p_den, p_reason, p_banked))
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
create or replace function pg_temp.corr(p_user int, p_req int, p_receipt uuid) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_receipt_correct_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req), p_receipt,
    format('{"reason": "x", "lines": [{"corrects_line_id": "%s", "quantity": "1"}]}', (select id from public.counter_receipt_lines where receipt_id = p_receipt and line_no = 1))))
$f$;
create or replace function pg_temp.refund_other(p_user int, p_req int, p_receipt uuid, p_amount bigint) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_refund_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req), p_receipt,
    format('[{"kind": "other", "amount_minor": %s}]', p_amount)))
$f$;
create or replace function pg_temp.sitedayclose(p_user int, p_req int, p_site uuid, p_date date) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_day_close_v1(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req), p_site, p_date))
$f$;
-- a till at the site [p_site]
create or replace function pg_temp.till(p_req int, p_name text, p_site uuid) returns uuid language sql as $f$
  select pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_till_save_v1(%L, %L, null, %L, %L, true)::text', pg_temp.u(101), pg_temp.u(p_req), p_name, p_site)), 'till_id')::uuid
$f$;
-- what the period of today says under [p_key]: each record by its name, with its site and its close
create or replace function pg_temp.filed(p_key text, p_name text) returns text language sql as $f$
  select string_agg((e ->> p_name) || ': ' || coalesce((select s.name from public.sites s where s.id::text = e ->> 'site_id'), 'no site') || ' '
                    || coalesce(nullif(e ->> 'day_close', ''), 'open'), ', ' order by e ->> p_name)
    from jsonb_array_elements(pg_temp.run_as(pg_temp.u(1), format('select public.counter_dsfinvk_period_v1(%L, %L, %L)::text',
           pg_temp.u(101), current_setting('t.today'), current_setting('t.today')))::jsonb -> p_key) e
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'sites-1@deskilo.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Zwei Filialen', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "multiSite": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key) values
  (pg_temp.u(801), pg_temp.u(101), 'Standard', 19, 'S', true, 'standard');
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'counter.fiscal_obligation', '"none"'::jsonb);
insert into public.sites (id, workspace_id, name) values (pg_temp.u(501), pg_temp.u(101), 'Dresden'), (pg_temp.u(502), pg_temp.u(101), 'Leipzig');
select set_config('t.today', public.workspace_today(pg_temp.u(101))::text, false);

do $d$ begin
  perform set_config('t.dresden', pg_temp.till(7001, 'Kasse D', pg_temp.u(501))::text, false);
  perform set_config('t.leipzig', pg_temp.till(7002, 'Kasse L', pg_temp.u(502))::text, false);
  perform set_config('t.sd', pg_temp.f(pg_temp.sopen(1, 7003, current_setting('t.dresden')::uuid, 1000), 'session_id'), false);
  perform set_config('t.sl', pg_temp.f(pg_temp.sopen(1, 7004, current_setting('t.leipzig')::uuid, 1000), 'session_id'), false);
  perform set_config('t.rd', pg_temp.sale(1, 7010, current_setting('t.dresden')::uuid, 'd', '10', 1000), false);
  perform set_config('t.rl', pg_temp.sale(1, 7020, current_setting('t.leipzig')::uuid, 'l', '20', 2000), false);
  perform set_config('t.e', pg_temp.entry(1, 7030, current_setting('t.sl')::uuid, 'paid_in', 300, 'change'), false);
  -- the sale in Dresden is taken back, and its money goes back by card: neither has a till session
  perform set_config('t.c', pg_temp.corr(1, 7040, pg_temp.f(current_setting('t.rd'), 'receipt_id')::uuid), false);
  perform set_config('t.f', pg_temp.refund_other(1, 7041, pg_temp.f(current_setting('t.c'), 'receipt_id')::uuid, 1000), false);
  perform set_config('t.x1', pg_temp.sclose(1, 7050, current_setting('t.sd')::uuid, 2000), false);
  perform set_config('t.x2', pg_temp.sclose(1, 7051, current_setting('t.sl')::uuid, 3300), false);
end $d$;
select is((select string_agg(left(current_setting('t.' || k), 1), '') from unnest(array['rd', 'rl', 'e', 'c', 'f', 'x1', 'x2']) k), '{{{{{{{', 'two sales, cash paid in, a correction, a refund, and both tills closed');

-- the export belongs to a business under the German till rules; the day above needed no TSE
update public.workspaces set feature_flags = feature_flags || '{"counterTseDe": true}' where id = pg_temp.u(101);
update public.setting_values set value = '"register_required"' where workspace_id = pg_temp.u(101) and key = 'counter.fiscal_obligation';

do $d$ begin perform set_config('t.day1', pg_temp.sitedayclose(1, 7060, pg_temp.u(501), current_setting('t.today')::date), false); end $d$;
select is(pg_temp.filed('receipts', 'kind') , 'correction: Dresden ' || pg_temp.f(current_setting('t.day1'), 'number')
   || ', sale: Dresden ' || pg_temp.f(current_setting('t.day1'), 'number') || ', sale: Leipzig open', 'Dresden has closed its day: what was sold there is under it, the sale in Leipzig under none');
do $d$ begin perform set_config('t.day2', pg_temp.sitedayclose(1, 7061, pg_temp.u(502), current_setting('t.today')::date), false); end $d$;
select is(pg_temp.filed('receipts', 'total_minor'), '1000: Dresden ' || pg_temp.f(current_setting('t.day1'), 'number') || ', 1000: Dresden ' || pg_temp.f(current_setting('t.day1'), 'number')
   || ', 2000: Leipzig ' || pg_temp.f(current_setting('t.day2'), 'number'), 'with both closed each receipt is under the close of its site');
select is(pg_temp.filed('cash_entries', 'kind'), 'paid_in: Leipzig ' || pg_temp.f(current_setting('t.day2'), 'number'), 'cash paid in goes with its till');
select is(pg_temp.filed('refunds', 'kind'), 'other: Dresden ' || pg_temp.f(current_setting('t.day1'), 'number'), 'a refund without cash goes with the receipt that was sold');
update public.counter_tills set site_id = null where id = current_setting('t.leipzig')::uuid;
select is(pg_temp.filed('cash_entries', 'kind'), 'paid_in: no site ' || pg_temp.f(current_setting('t.day2'), 'number'), 'a till that has left its site since keeps the close it was counted in');
select ok(not has_function_privilege('authenticated', 'public.counter_dsfinvk_filed_under(uuid, uuid, uuid)', 'execute'), 'which close a session belongs to is asked through the period alone');

select * from finish();
rollback;
