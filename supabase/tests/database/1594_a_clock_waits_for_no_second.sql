-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The run of every minute holds the clock of each business with a chosen date (#5759): it waits for the first one only, and
-- what it holds it has for the rest of its transaction. That it goes past one that somebody reads takes two sessions:
-- scripts/workspace_clock_race.sh.
begin;
select plan(7);

do $$
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  values ('00000000-0000-4000-8000-000000159400', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'clock-two@deskilo.test', '', now(), now(), now());
  insert into public.workspaces (id, name, environment, country_code, currency_code, timezone, created_by, feature_flags) values
    ('00000000-0000-4000-8000-000000159401', 'Clock one', 'dev', 'FR', 'EUR', 'Europe/Paris', '00000000-0000-4000-8000-000000159400', '{"systemDate": true}'),
    ('00000000-0000-4000-8000-000000159402', 'Clock two', 'dev', 'FR', 'EUR', 'Europe/Paris', '00000000-0000-4000-8000-000000159400', '{"systemDate": true}');
  set local session_replication_role = replica; -- the date is chosen by nobody here, so the mark of who chose it is left out
  insert into public.workspace_clocks (workspace_id, company_id, chosen_at, stands_at)
  select w.id, w.id, '2031-01-07 09:00+01', '2031-01-07 09:00+01' from public.workspaces w where w.name in ('Clock one', 'Clock two');
  set local session_replication_role = origin;
end $$;

select is(has_function_privilege('authenticated', 'public.workspace_clock_hold_next(uuid)', 'execute'), false, 'nobody who is signed in holds a clock with it');
select is(coalesce(current_setting('deskilo.clock_held', true), ''), '', 'nothing is held at first');
-- Making a business takes locks as well, and how many is a matter of the server: what counts is what the run adds.
create temp table locks_before as
  select l.classid, l.objid, l.objsubid from pg_locks l where l.pid = pg_backend_pid() and l.locktype = 'advisory' and l.mode = 'ExclusiveLock' and l.granted;
select is(public.workspace_clock_hold_next('00000000-0000-4000-8000-000000159401'), true, 'the first clock is held');
select is(public.workspace_clock_hold_next('00000000-0000-4000-8000-000000159402'), true, 'a further one is held when it is free');
select is(public.workspace_clock_hold_next('00000000-0000-4000-8000-000000159401'), true, 'one that the run has already is its own');
select is((select count(*)::integer from (select l.classid, l.objid, l.objsubid from pg_locks l where l.pid = pg_backend_pid() and l.locktype = 'advisory'
            and l.mode = 'ExclusiveLock' and l.granted except select * from locks_before) added), 4,
  'each business has two locks: that of its invoices and that of its clock');
do $$ begin perform public.workspace_clock_days_tick(); end $$;
select is((select count(*)::integer from public.workspace_clocks c join public.workspaces w on w.id = c.workspace_id
            where w.name in ('Clock one', 'Clock two') and c.jobs_at = '2031-01-07 09:00+01'), 2, 'the run gives both their minutes');

select * from finish();
rollback;
