-- SPDX-License-Identifier: AGPL-3.0-or-later
-- 1546: a chosen date that runs on, over the end of a month and over both nights in which the clocks change; and the last of January at
-- half past four for two people on two devices. Midnight on an ordinary day stands in 1528. Rolled back.
begin;
select no_plan();
create function pg_temp.u(n int) returns uuid language sql immutable as $f$ select ('15460001-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $f$;
-- what a person gets from a call, or the code of its refusal; 0 is the server itself
create function pg_temp.as_(p_user int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', case when p_user > 0 then jsonb_build_object('sub', pg_temp.u(p_user), 'role', 'authenticated', 'aal', 'aal2')::text else '' end, true);
  if p_user > 0 then execute 'set local role authenticated'; end if;
  begin execute p_sql into v;
  exception when others then get stacked diagnostics d = pg_exception_detail; v := 'ERR ' || sqlstate || coalesce(' ' || (case when d like '{%' then d::jsonb ->> 'reason' end), ''); end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'turns-' || n || '@example.test', '', now(), now(), now() from generate_series(1, 3) n;
insert into public.workspaces (id, name, environment, country_code, currency_code, timezone, created_by, feature_flags)
values (pg_temp.u(101), 'Synthetic', 'dev', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"systemDate": true, "moneyTab": true, "expenses": true, "scheduledExpenses": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) select pg_temp.u(210 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n = 1, 'active', '2020-01-01' from generate_series(1, 3) n;
create function pg_temp.sets_running(p_local text, p_runs boolean) returns text language sql as $f$
  select pg_temp.as_(1, format('select ''ok'' from public.set_workspace_clock_v1(%L, %L, %s, %s) x where x is not null', pg_temp.u(101), p_local,
    coalesce((select revision from public.workspace_clocks where workspace_id = pg_temp.u(101)), 0), p_runs::text)) $f$;
create function pg_temp.local_() returns text language sql as $f$ select to_char(public.business_now(pg_temp.u(101)) at time zone 'Europe/Paris', 'YYYY-MM-DD HH24:MI') $f$;
-- real time passes, and the run of every minute takes the business over midnight where it is due
create function pg_temp.passes(p_time interval) returns text language plpgsql as $f$
begin
  update public.workspace_clocks set moved_at = moved_at - p_time where workspace_id = pg_temp.u(101);
  perform set_config('deskilo.clock', '', true);
  perform public.workspace_clock_days_tick();
  return pg_temp.local_();
end $f$;

-- ── October: the hour from two to three comes twice ──
select is(pg_temp.sets_running('2026-10-24T23:50', true) || ' ' || pg_temp.local_(), 'ok 2026-10-24 23:50', 'it runs on from the evening before the clocks go back');
select is(pg_temp.passes('12 minutes'), '2026-10-25 00:02', 'over midnight');
select is(pg_temp.passes('150 minutes') || to_char(public.business_now(pg_temp.u(101)) at time zone 'UTC', ' HH24:MI'), '2026-10-25 02:32 00:32', 'half past two for the first time');
select is(pg_temp.passes('60 minutes') || to_char(public.business_now(pg_temp.u(101)) at time zone 'UTC', ' HH24:MI'), '2026-10-25 02:32 01:32', 'an hour later half past two again');
select is(pg_temp.passes('60 minutes'), '2026-10-25 03:32', 'and then half past three');
-- ── the end of a month ──
insert into public.expense_schedules (workspace_id, member_id, title, description, amount_cents, unit, every, starts_on, anchor_on, next_due, status)
values (pg_temp.u(101), pg_temp.u(211), 'Synthetic rent', '', 5000, 'month', 1, '2026-09-01', '2026-09-01', '2026-09-01', 'active');
select is(pg_temp.sets_running('2026-08-31T23:50', true) || ' ' || pg_temp.local_(), 'ok 2026-08-31 23:50', 'it runs on from the last evening of August');
select is(pg_temp.passes('12 minutes'), '2026-09-01 00:02', 'into September');
select is((select string_agg(due_on::text, ' ') from public.expense_occurrences where workspace_id = pg_temp.u(101)), '2026-09-01', 'the rent of the new month is there');
select is(pg_temp.passes('3 minutes') || ' ' || (select count(*) from public.expense_occurrences where workspace_id = pg_temp.u(101)), '2026-09-01 00:05 1', 'and stays one when the clock goes on');
-- ── March: the hour from two to three does not exist ──
select is(pg_temp.sets_running('2026-03-28T23:50', true) || ' ' || pg_temp.local_(), 'ok 2026-03-28 23:50', 'it runs on from the evening before the clocks go forward');
select is(pg_temp.passes('12 minutes'), '2026-03-29 00:02', 'over midnight');
select is(pg_temp.passes('117 minutes'), '2026-03-29 01:59', 'a minute before two');
select is(pg_temp.passes('2 minutes'), '2026-03-29 03:01', 'two minutes later a minute past three');
-- ── the last of January, two people at the same moment ──
select is(pg_temp.sets_running('2026-01-31T16:30', false), 'ok', 'the last of January, half past four, standing still');
create temp table made as select n, pg_temp.as_(n, format('select public.submit_expense(%L, %s, ''other'', ''Synthetic'')::text', pg_temp.u(101), 100 * n)) as answer from generate_series(2, 3) n;
select is((select count(*)::int from made where answer not like 'ERR%'), 2, 'each of the two hands in an expense');
select is((select string_agg(to_char(e.created_at at time zone 'Europe/Paris', 'YYYY-MM-DD HH24:MI'), ', ') from public.events e where e.workspace_id = pg_temp.u(101) and e.type = 'expense' and e.created_at < '2026-02-01'),
  '2026-01-31 16:30, 2026-01-31 16:30', 'both on the last of January at half past four');
select is(pg_temp.as_(1, format('select ''ok'' from public.set_workspace_clock_v1(%L, ''2026-01-30T09:00'', %s) x', pg_temp.u(101), (select revision - 1 from public.workspace_clocks where workspace_id = pg_temp.u(101)))),
  'ERR DKT03', 'a device that still shows the date before does not change it');
select * from finish();
rollback;
