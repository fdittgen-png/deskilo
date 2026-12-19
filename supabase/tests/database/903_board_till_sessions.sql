-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4457 (1198): a till board's session commands act on the till of its lease only. Through the board functions: the
-- session opened with its float, once per request (terminal_session_open); cash in and out, once per request, and never
-- into another till's session (terminal_cash_entry); the expected cash hidden from the counter while the drawer is
-- counted blind (terminal_blind_count); the count closed with its difference and the difference's reason
-- (terminal_count_close); a second close, or an entry after it, refused as the session is no longer open
-- (terminal_close_race); and the day of the till's site closed and read back as a short summary (terminal_day_close).
-- Rolled back.
begin;
select plan(27);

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
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
create or replace function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k else p end
$f$;
create or replace function pg_temp.till(p_user int, p_req int, p_name text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_till_save_v1(%L, %L, null, %L, null, true)::text', pg_temp.u(101), pg_temp.u(p_req), p_name))
$f$;
-- the app's own functions, for the other till
create or replace function pg_temp.sopen(p_user int, p_req int, p_till uuid, p_float bigint) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_session_open_v1(%L, %L, %L, %s, null)::text', pg_temp.u(101), pg_temp.u(p_req), p_till, p_float))
$f$;
create or replace function pg_temp.sclose(p_user int, p_req int, p_session uuid, p_counted bigint) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_session_close_v1(%L, %L, %L, %s, null, null, 0)::text', pg_temp.u(101), pg_temp.u(p_req), p_session, p_counted))
$f$;
-- the board's: the till is the lease's, given by the edge function
create or replace function pg_temp.bstate(p_user int, p_till uuid) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_board_session_v1(%L, %L)::text', pg_temp.u(101), p_till))
$f$;
create or replace function pg_temp.bopen(p_user int, p_till uuid, p_req int, p_float bigint) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_board_session_open_v1(%L, %L, %L, %s, null)::text', pg_temp.u(101), p_till, pg_temp.u(p_req), p_float))
$f$;
create or replace function pg_temp.bentry(p_user int, p_till uuid, p_req int, p_session uuid, p_kind text, p_amount bigint, p_reason text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_board_cash_entry_v1(%L, %L, %L, %L, %L, %s, %L)::text', pg_temp.u(101), p_till, pg_temp.u(p_req), p_session, p_kind, p_amount, p_reason))
$f$;
create or replace function pg_temp.bexp(p_user int, p_till uuid, p_session uuid) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_board_session_expected_v1(%L, %L, %L)::text', pg_temp.u(101), p_till, p_session))
$f$;
create or replace function pg_temp.bclose(p_user int, p_till uuid, p_req int, p_session uuid, p_counted bigint, p_reason text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_board_session_close_v1(%L, %L, %L, %L, %s, null, %L)::text', pg_temp.u(101), p_till, pg_temp.u(p_req), p_session, p_counted, p_reason))
$f$;
create or replace function pg_temp.bday(p_user int, p_till uuid, p_req int) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_board_day_close_v1(%L, %L, %L, %L)::text', pg_temp.u(101), p_till, pg_temp.u(p_req), public.workspace_today(pg_temp.u(101))))
$f$;
create or replace function pg_temp.breport(p_user int, p_till uuid, p_close uuid) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_board_day_report_v1(%L, %L, %L)::text', pg_temp.u(101), p_till, p_close))
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'bsess-' || n || '@deskilo.test', '', now(), now(), now() from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Board sessions', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "counterEmbeddedTerminal": true}',
   '{"member": ["issueInvoices"], "admin": ["issueInvoices", "viewFinances", "recordOutgoingPayments"]}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active');
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'counter.fiscal_obligation', '"none"'::jsonb);

do $setup$
begin
  perform set_config('t.a', pg_temp.f(pg_temp.till(1, 85201, 'Till A'), 'till_id'), false);
  perform set_config('t.b', pg_temp.f(pg_temp.till(1, 85202, 'Till B'), 'till_id'), false);
  perform set_config('t.sb', pg_temp.f(pg_temp.sopen(1, 85203, current_setting('t.b')::uuid, 0), 'session_id'), false);
end
$setup$;

-- terminal_session_open
select is(pg_temp.f(pg_temp.bstate(2, current_setting('t.a')::uuid), 'session'), null, 'a closed till: the board reads no session');
select is(pg_temp.f(pg_temp.bstate(2, current_setting('t.a')::uuid), 'business_date'), public.workspace_today(pg_temp.u(101))::text,
  'and the business day it closes');
select is(left(pg_temp.bopen(2, null, 85210, 5000), 9), 'ERR DKL02', 'a board without its lease''s till opens nothing');
do $open$
begin
  perform set_config('t.sa', pg_temp.f(pg_temp.bopen(2, current_setting('t.a')::uuid, 85211, 5000), 'session_id'), false);
end
$open$;
select is((select till_id::text || ' ' || float_minor from public.counter_till_sessions where id = current_setting('t.sa')::uuid),
  current_setting('t.a') || ' 5000', 'the board opens its lease''s till with its float');
select is(pg_temp.f(pg_temp.bopen(2, current_setting('t.a')::uuid, 85211, 5000), 'session_id') || ' '
          || pg_temp.f(pg_temp.bopen(2, current_setting('t.a')::uuid, 85211, 5000), 'replayed'),
  current_setting('t.sa') || ' true', 'the same open sent again answers as the first');
select is(left(pg_temp.bopen(2, current_setting('t.a')::uuid, 85212, 5000), 9), 'ERR DKL12', 'a second open of an open till is refused');
select is(pg_temp.f(pg_temp.bstate(2, current_setting('t.a')::uuid), 'session')::jsonb ->> 'id', current_setting('t.sa'),
  'the board reads its till''s open session');

-- terminal_cash_entry
select is(pg_temp.f(pg_temp.bentry(2, current_setting('t.a')::uuid, 85220, current_setting('t.sa')::uuid, 'paid_in', 1000, 'change'), 'kind'),
  'paid_in', 'a paid-in goes into the session');
select is(pg_temp.f(pg_temp.bentry(2, current_setting('t.a')::uuid, 85220, current_setting('t.sa')::uuid, 'paid_in', 1000, 'change'), 'replayed'),
  'true', 'sent again it answers as the first');
select is((select count(*)::int from public.counter_cash_entries where request_id = pg_temp.u(85220)), 1, 'and is recorded once');
select is(pg_temp.f(pg_temp.bentry(2, current_setting('t.a')::uuid, 85221, current_setting('t.sa')::uuid, 'paid_out', 300, 'expense'), 'kind'),
  'paid_out', 'a paid-out with its reason');
select is(left(pg_temp.bentry(2, current_setting('t.a')::uuid, 85222, current_setting('t.sa')::uuid, 'paid_out', 300, 'not_a_reason'), 9),
  'ERR DKL13', 'a reason not on the business''s list is refused');
select is(pg_temp.bentry(2, current_setting('t.a')::uuid, 85223, current_setting('t.sb')::uuid, 'paid_in', 100, 'change'),
  'ERR DKL12 {"reason": "session_unknown"}', 'a board of till A puts nothing into till B''s session');
select is((select count(*)::int from public.counter_cash_entries where session_id = current_setting('t.sb')::uuid), 0, 'which stays as it was');

-- terminal_blind_count
select is(left(pg_temp.bexp(2, current_setting('t.a')::uuid, current_setting('t.sa')::uuid), 9), 'ERR DKN01',
  'counted blind, the counter is not told the expected cash');
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'counter.blind_count', 'false'::jsonb);
select is(pg_temp.f(pg_temp.bexp(2, current_setting('t.a')::uuid, current_setting('t.sa')::uuid), 'expected_minor'), '5700',
  'not counted blind, the float, the paid-in and the paid-out make the expected cash');
select is(pg_temp.bexp(2, current_setting('t.a')::uuid, current_setting('t.sb')::uuid), 'ERR DKL12 {"reason": "session_unknown"}',
  'nor is it told another till''s');

-- terminal_count_close
select is(pg_temp.bclose(2, current_setting('t.a')::uuid, 85230, current_setting('t.sa')::uuid, 5600, null),
  'ERR DKL13 {"reason": "difference_reason"}', 'a count with a difference asks for its reason');
select is(pg_temp.f(pg_temp.bclose(2, current_setting('t.a')::uuid, 85231, current_setting('t.sa')::uuid, 5600, 'counting_error'), 'difference_minor'),
  '-100', 'with it, the session closes with its difference');
select is(pg_temp.f(pg_temp.bclose(2, current_setting('t.a')::uuid, 85231, current_setting('t.sa')::uuid, 5600, 'counting_error'), 'replayed'),
  'true', 'the same close sent again answers as the first');

-- terminal_close_race
select is(pg_temp.bclose(2, current_setting('t.a')::uuid, 85232, current_setting('t.sa')::uuid, 5700, null),
  'ERR DKL12 {"reason": "closed"}', 'a second close of the session is refused');
select is(pg_temp.bentry(2, current_setting('t.a')::uuid, 85233, current_setting('t.sa')::uuid, 'paid_in', 100, 'change'),
  'ERR DKL12 {"reason": "closed"}', 'and so is an entry after the close');
select is(pg_temp.bclose(2, current_setting('t.a')::uuid, 85234, current_setting('t.sb')::uuid, 0, null),
  'ERR DKL12 {"reason": "session_unknown"}', 'a board of till A does not close till B');

-- terminal_day_close
do $closeb$
begin
  perform pg_temp.sclose(1, 85240, current_setting('t.sb')::uuid, 0);
end
$closeb$;
select is(left(pg_temp.bday(2, current_setting('t.a')::uuid, 85241), 9), 'ERR DKN01', 'a cashier who may not see the finances closes no day');
do $day$
begin
  perform set_config('t.day', pg_temp.bday(1, current_setting('t.a')::uuid, 85242), false);
end
$day$;
select is(pg_temp.f(current_setting('t.day'), 'sessions') || ' ' || (pg_temp.f(current_setting('t.day'), 'number') is not null)::text,
  '2 true', 'the day of the till''s site closes, with both sessions, answered as its summary');
select is(pg_temp.f(pg_temp.breport(1, current_setting('t.a')::uuid, pg_temp.f(current_setting('t.day'), 'day_close_id')::uuid), 'number'),
  pg_temp.f(current_setting('t.day'), 'number'), 'the board reads the summary again');
select is(pg_temp.breport(1, current_setting('t.a')::uuid, pg_temp.u(999)), 'ERR DKL14 {"reason": "day_unknown"}',
  'an unknown day close is answered as such');

select * from finish();
rollback;
