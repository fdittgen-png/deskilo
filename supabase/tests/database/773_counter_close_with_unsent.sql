-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4961 (1177): a manager closes a drawer while a device still holds offline sales of the session it has not sent. The close
-- records it, with the number of sales and their cash or neither when the device could not read its store; a cashier cannot;
-- the shape is refused when half given; the till journal's till_closed line and the day close's session rows carry it, and
-- an ordinary close carries nothing new. Rolled back.
begin;
select plan(16);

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
create or replace function pg_temp.sqlstate_of(p_sql text) returns text language plpgsql as $f$
begin execute p_sql; return 'none'; exception when others then return sqlstate; end
$f$;
create or replace function pg_temp.sopen(p_user int, p_req int, p_till uuid, p_float bigint) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_session_open_v1(%L, %L, %L, %s, null::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req), p_till, p_float))
$f$;
-- the close as the app sends it today (seven arguments)
create or replace function pg_temp.sclose(p_user int, p_req int, p_session uuid, p_counted bigint) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_session_close_v1(%L, %L, %L, %s, null::jsonb, null, 0)::text', pg_temp.u(101), pg_temp.u(p_req), p_session, p_counted))
$f$;
-- the close with the exception
create or replace function pg_temp.sanyway(p_user int, p_req int, p_session uuid, p_counted bigint, p_anyway boolean, p_count int, p_minor bigint) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_session_close_v1(%L, %L, %L, %s, null::jsonb, null, 0, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), p_session, p_counted, p_anyway, p_count, p_minor))
$f$;
create or replace function pg_temp.closed_line(p_session text) returns jsonb language sql as $f$
  select e.body::jsonb from public.counter_journal_entries e where e.workspace_id = pg_temp.u(101) and e.kind = 'till_closed' and e.body::jsonb ->> 'session_id' = p_session
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'cunsent-' || n || '@deskilo.test', '', now(), now(), now() from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Till unsent', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "counterIscaFr": true}',
   '{"member": ["issueInvoices"], "admin": ["issueInvoices", "viewFinances", "recordOutgoingPayments"]}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active');
-- #4932 (1183): this business's tills are commissioned outside this test: an owner's exemption stands for the evidence
insert into public.counter_exemptions (workspace_id, country_code, basis, expires_at, granted_by_member_id)
select w.id, w.country_code, 'fixture: the commissioning is proved in 777', now() + make_interval(days => 1), pg_temp.u(201)
  from public.workspaces w where w.id = pg_temp.u(101);
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key)
values (pg_temp.u(801), pg_temp.u(101), 'Standard', 20, 'S', true, 'standard');
select set_config('t.till', pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_till_save_v1(%L, %L, null, %L, null, true)::text', pg_temp.u(101), pg_temp.u(7001), 'Till 1')), 'till_id'), false);

-- ── the columns, and a half-given exception ──
select is((select count(*)::int from information_schema.columns where table_schema = 'public' and table_name = 'counter_till_sessions'
           and column_name in ('closed_with_unsent', 'unsent_count', 'unsent_minor')), 3, 'a session has the three facts of a close anyway');
select set_config('t.s1', pg_temp.f(pg_temp.sopen(2, 7002, current_setting('t.till')::uuid, 5000), 'session_id'), false);
select is(left(pg_temp.sanyway(1, 7003, current_setting('t.s1')::uuid, 5000, false, 1, 1000), 9), 'ERR DKL02', 'unsent sales are named only with the exception');
select is(left(pg_temp.sanyway(1, 7004, current_setting('t.s1')::uuid, 5000, true, 1, null), 9), 'ERR DKL02', 'a count without its cash is refused');
select is(left(pg_temp.sanyway(1, 7005, current_setting('t.s1')::uuid, 5000, true, 0, 0), 9), 'ERR DKL02', 'and so is a count of no sale');

-- ── who closes anyway ──
select is(left(pg_temp.sanyway(2, 7006, current_setting('t.s1')::uuid, 5000, true, 1, 1000), 9), 'ERR DKN01',
  'the cashier who opened the session does not close it while sales wait: only someone who manages the sites');
select is((select state from public.counter_till_sessions where id = current_setting('t.s1')::uuid), 'open', 'and the session stays open');

-- ── a manager closes anyway: on the session, in the answer, on a replay and in the journal ──
select set_config('t.c1', pg_temp.sanyway(1, 7007, current_setting('t.s1')::uuid, 5000, true, 1, 1000), false);
select is(pg_temp.f(current_setting('t.c1'), 'closed_with_unsent') || ' ' || pg_temp.f(current_setting('t.c1'), 'unsent_count') || ' ' || pg_temp.f(current_setting('t.c1'), 'unsent_minor'),
  'true 1 1000', 'the answer names the exception and what the device held');
select is((select (closed_with_unsent, unsent_count, unsent_minor)::text from public.counter_till_sessions where id = current_setting('t.s1')::uuid),
  '(t,1,1000)', 'the session records that it was closed anyway, with 1 sale of 10.00 still on the device');
select is(pg_temp.f(pg_temp.sanyway(1, 7007, current_setting('t.s1')::uuid, 5000, true, 1, 1000), 'replayed'), 'true', 'a lost answer recovers the same close');
select is((select pg_temp.closed_line(current_setting('t.s1')) - 'session_id' - 'closed_at'),
  '{"counted_minor": 5000, "expected_minor": 5000, "difference_minor": 0, "closed_with_unsent": true, "unsent_count": 1, "unsent_minor": 1000}'::jsonb,
  'the till journal''s till_closed line carries the exception');
select is(pg_temp.sqlstate_of(format('update public.counter_till_sessions set closed_with_unsent = false, unsent_count = null, unsent_minor = null where id = %L', current_setting('t.s1'))),
  'DKL03', 'a closed session''s exception is never edited away');

-- ── a device that could not read its store: the exception without figures ──
select set_config('t.s2', pg_temp.f(pg_temp.sopen(2, 7008, current_setting('t.till')::uuid, 5000), 'session_id'), false);
select pg_temp.sanyway(1, 7009, current_setting('t.s2')::uuid, 5000, true, null, null);
select is((select (closed_with_unsent, unsent_count is null, unsent_minor is null)::text from public.counter_till_sessions where id = current_setting('t.s2')::uuid),
  '(t,t,t)', 'a close anyway on a device that could not read its store records the exception and no figure');
select is(pg_temp.closed_line(current_setting('t.s2')) ->> 'closed_with_unsent' || ' ' || (pg_temp.closed_line(current_setting('t.s2')) ? 'unsent_count')::text,
  'true false', 'and its journal line says so without inventing a count');

-- ── an ordinary close is unchanged ──
select set_config('t.s3', pg_temp.f(pg_temp.sopen(2, 7010, current_setting('t.till')::uuid, 5000), 'session_id'), false);
select is(pg_temp.f(pg_temp.sclose(2, 7011, current_setting('t.s3')::uuid, 5000), 'closed_with_unsent'), null, 'the cashier''s ordinary close answers as before');
select is((select closed_with_unsent::text || ' ' || (pg_temp.closed_line(current_setting('t.s3')) ? 'closed_with_unsent')::text from public.counter_till_sessions where id = current_setting('t.s3')::uuid),
  'false false', 'and records no exception, on the session or in its journal line');

-- ── the day close names each session's exception ──
select is((select string_agg(x, ',' order by x)
           from (select coalesce(s ->> 'closed_with_unsent', '-') || '/' || coalesce(s ->> 'unsent_count', '-') || '/' || coalesce(s ->> 'unsent_minor', '-') as x from jsonb_array_elements(pg_temp.run_as(pg_temp.u(1), format('select public.counter_day_close_v1(%L, %L, null, %L)::text', pg_temp.u(101), pg_temp.u(7012), public.workspace_today(pg_temp.u(101))))::jsonb -> 'report' -> 'sessions') s) rows),
  '-/-/-,true/-/-,true/1/1000', 'the day close''s rows carry the exception of the two sessions closed anyway, and nothing on the ordinary one');

select * from finish();
rollback;
