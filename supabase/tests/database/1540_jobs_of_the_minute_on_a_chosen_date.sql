-- SPDX-License-Identifier: AGPL-3.0-or-later
-- 1540: whose jobs run when. The first business is in real time, the second stands on a chosen date: the run of the server leaves the
-- second alone, the minute of the clock works for it by its own time, once, and a job that fails stops the day and is named. Rolled back.
begin;
select no_plan();
create function pg_temp.u(n int) returns uuid language sql immutable as $f$ select ('15380000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $f$;
-- what a person gets from a call, or the code of its refusal; 0 is the server itself
create function pg_temp.as_(p_user int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', case when p_user > 0 then jsonb_build_object('sub', pg_temp.u(p_user), 'role', 'authenticated', 'aal', 'aal2')::text else '' end, true);
  if p_user > 0 then execute 'set local role authenticated'; end if;
  begin execute p_sql into v;
  exception when others then get stacked diagnostics d = pg_exception_detail; v := 'ERR ' || sqlstate || ' ' || left(sqlerrm, 90) || coalesce(' ' || (case when d like '{%' then d::jsonb ->> 'reason' end), ''); end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'minute-' || n || '@example.test', '', now(), now(), now() from generate_series(1, 2) n;
insert into public.workspaces (id, name, environment, country_code, currency_code, timezone, created_by, feature_flags)
select pg_temp.u(100 + n), 'Minute ' || n, 'dev', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"systemDate": true, "services": true, "sessions": true, "sessionNotices": true}' from generate_series(1, 2) n;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + 10 * w + n), pg_temp.u(100 + w), pg_temp.u(n), n = 1, n = 1, 'active', '2026-01-01' from generate_series(1, 2) w, generate_series(1, 2) n;
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) select pg_temp.u(300 + w), pg_temp.u(100 + w), 'Yoga', 0, 60, 'class', 8, 'on_site' from generate_series(1, 2) w;
insert into public.session_rooms (id, workspace_id, name, kind, capacity) select pg_temp.u(400 + w), pg_temp.u(100 + w), 'Studio', 'yoga', 12 from generate_series(1, 2) w;
insert into public.session_practitioners (id, workspace_id, display_name) select pg_temp.u(800 + w), pg_temp.u(100 + w), 'Teacher' from generate_series(1, 2) w;
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) select pg_temp.u(100 + w), pg_temp.u(800 + w), pg_temp.u(300 + w) from generate_series(1, 2) w;
-- the days are counted from today: 1 a class of three days ago, 2 one in two days, 3 one in four days, each with a person who did not come
create function pg_temp.day_(n int, p_time time) returns timestamptz language sql stable as $f$ select ((now() at time zone 'Europe/Paris')::date + n + p_time) at time zone 'Europe/Paris' $f$;
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state)
select pg_temp.u(900 + 10 * w + s.n), pg_temp.u(100 + w), pg_temp.u(300 + w), pg_temp.u(800 + w), pg_temp.u(400 + w), pg_temp.day_(s.d, '10:00'), pg_temp.day_(s.d, '11:00'), 8, 'single', 'scheduled'
  from generate_series(1, 2) w, (values (1, -3), (2, 2), (3, 4)) s(n, d);
insert into public.session_bookings (id, workspace_id, session_id, member_id, state)
select pg_temp.u(500 + 10 * w + n), pg_temp.u(100 + w), pg_temp.u(900 + 10 * w + n), pg_temp.u(202 + 10 * w), 'booked' from generate_series(1, 2) w, generate_series(1, 3) n;
create function pg_temp.states(w int) returns text language sql stable as $f$ select string_agg(state, ' ' order by id) from public.session_bookings where workspace_id = pg_temp.u(100 + w) $f$;
create function pg_temp.start_(p_job text) returns void language plpgsql as $f$
begin execute (select s.command from public.scheduled_jobs() s where s.job = p_job); perform set_config('deskilo.clock', '', true); end $f$;
create function pg_temp.sets(p_local timestamp) returns text language sql as $f$
  select pg_temp.as_(1, format('select public.set_workspace_clock_v1(%L, %L, %s)::text', pg_temp.u(102), p_local, coalesce((select revision from public.workspace_clocks where workspace_id = pg_temp.u(102)), 0))) $f$;
create function pg_temp.runs() returns jsonb language plpgsql as $f$
declare v text;
begin
  for i in 1..9 loop
    v := pg_temp.as_(1, format('select public.workspace_day_run_v1(%L)::text', pg_temp.u(102)));
    if v like 'ERR%' then return to_jsonb(v); end if;
    exit when v::jsonb ->> 'stopped' is not null or (v::jsonb ->> 'days_left')::int = 0;
  end loop;
  return v::jsonb;
end $f$;
create function pg_temp.lines() returns text language sql stable as $f$
  select string_agg(day - (now() at time zone 'Europe/Paris')::date || ' ' || job || ' ' || outcome || ' ' || coalesce(made::text, '-') || coalesce(' ' || code, ''), ', ' order by day, place)
    from public.workspace_clock_days where workspace_id = pg_temp.u(102) and place > 10 $f$;
create function pg_temp.breaks() returns trigger language plpgsql as $f$ begin raise exception 'a planned failure' using errcode = 'P0001'; end $f$;
-- what the two are at, the first in real time and the second at its own
select isnt(pg_temp.sets((now() at time zone 'Europe/Paris')::date - 4 + time '09:00'), null, 'the second business goes four days back');
select pg_temp.start_('deskilo-session-attendance');
select is(pg_temp.states(1) || ' / ' || pg_temp.states(2), 'no_show booked booked / booked booked booked', 'the run of the server closes the class of the first alone');
select pg_temp.start_('deskilo-clock-days');
select is(pg_temp.states(2), 'booked booked booked', 'by its own time no class is over yet');
-- a week forward: the class of day two cannot be closed
select matches(pg_temp.sets((now() at time zone 'Europe/Paris')::date + 3 + time '09:00'), '"days_left": 7', 'seven days are to be run through');
create trigger breaks before update on public.session_bookings for each row when (new.id = '15380000-0000-4000-8000-000000000522') execute function pg_temp.breaks();
select is((pg_temp.runs() -> 'stopped') - 'day', '{"job": "deskilo-session-attendance", "code": "DKT06", "reason": "P0001"}', 'a job of the minute that fails stops the day and is named, with its own code beside');
select is(pg_temp.states(2) || ' ' || (select (stands_at = pg_temp.day_(2, '09:00')) || ' ' || (jobs_at = stands_at) from public.workspace_clocks), 'no_show booked booked true true', 'the business stands where the last whole day ended');
select matches(pg_temp.lines(), '3 deskilo-session-attendance failed - DKT06$', 'the day has the failure in its record');
drop trigger breaks on public.session_bookings;
select is(pg_temp.runs() -> 'stopped', 'null'::jsonb, 'once the cause is gone the day runs through');
select matches(pg_temp.lines(), '^-2 deskilo-session-attendance done 1, .*3 deskilo-session-attendance done 1$', 'each class was closed on the day it was due, by one run');
-- nothing twice: neither by the real minute nor by a date that goes back
create temp table before as select count(*) as n from public.session_notices where workspace_id = pg_temp.u(102);
select pg_temp.start_(j) from unnest(array['deskilo-session-attendance', 'deskilo-session-notices', 'deskilo-clock-days', 'deskilo-clock-days']) j;
select matches(pg_temp.sets((now() at time zone 'Europe/Paris')::date + 1 + time '09:00'), '"days_left": 0', 'the date goes two days back');
select pg_temp.start_('deskilo-clock-days');
select is(pg_temp.states(1) || ' / ' || pg_temp.states(2), 'no_show booked booked / no_show no_show booked', 'the first is not touched, the second is not worked through again');
select is((select count(*) || ' ' || count(distinct (booking_id, kind, occasion)) from public.session_notices where workspace_id = pg_temp.u(102)), (select n || ' ' || n from before), 'no notice is told twice');
select is((select jobs_at = stands_at from public.workspace_clocks), true, 'its jobs go on from where it stands now');
-- given back to real time the server works for it again
select is(pg_temp.as_(1, format('select public.reset_workspace_clock_v1(%L, %s)::text', pg_temp.u(102), (select revision from public.workspace_clocks))) like 'ERR%', false, 'the business goes back to real time');
select is(public.business_job_serves(pg_temp.u(102)), true, 'and the run of the server serves it again');
select * from finish();
rollback;
