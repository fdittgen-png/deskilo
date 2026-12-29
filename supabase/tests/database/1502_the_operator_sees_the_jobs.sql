-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Whoever runs the installation reads what its jobs did: fine, stuck, failed as a whole, late, never run, switched off, not
-- scheduled or not set up, and what does not run by itself where the database has no scheduler. The list of jobs is the one the
-- migrations schedule; a time between two runs is read from every schedule; the history that is read covers two days of all jobs
-- and is found over the index. Nobody else and no assistant reads it, and no message, secret, name or amount is in it.
begin;
select plan(43);

-- the moment the tests ask about, far from now: what a scheduler writes beside them is old history and no more
create function pg_temp.t() returns timestamptz language sql immutable as $f$ select '2031-01-01 12:00+00'::timestamptz $f$;
create sequence pg_temp.runs start 1000000000000;
-- a run of [p_job] that began [p_ago] before that moment
create function pg_temp.ran(p_job text, p_ago interval, p_status text default 'succeeded', p_message text default '1 row') returns void language sql as $f$
  insert into cron.job_run_details (jobid, runid, username, status, return_message, start_time, end_time)
  select (select j.jobid from cron.job j where j.jobname = 'deskilo-' || p_job), nextval('pg_temp.runs'), current_user, p_status, p_message,
         pg_temp.t() - p_ago, pg_temp.t() - p_ago + interval '1 second'
$f$;
create function pg_temp.job(p_job text, p_items int default 100) returns jsonb language sql as $f$
  select x from jsonb_array_elements(public.jobs_state(pg_temp.t(), p_items) -> 'jobs') x where x ->> 'job' = 'deskilo-' || p_job
$f$;
create function pg_temp.state(p_job text) returns text language sql as $f$ select pg_temp.job(p_job) ->> 'state' $f$;
-- the jobs that are in the state [p_state]
create function pg_temp.those(p_state text) returns text language sql as $f$
  select string_agg(substr(x ->> 'job', 9), ' ' order by x ->> 'job' collate "C") from jsonb_array_elements(public.jobs_state(pg_temp.t(), 0) -> 'jobs') x
   where x ->> 'state' = p_state
$f$;
create function pg_temp.u(n int) returns uuid language sql immutable as $f$ select ('00000000-0000-0000-1502-' || lpad(n::text, 12, '0'))::uuid $f$;
-- what person [n] gets from the function of the page; [p_more]: what else the session says of itself
create function pg_temp.page(n int, p_more jsonb default '{}') returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal1') || p_more)::text, true);
  set local role authenticated;
  begin
    v := public.instance_jobs_v1()::text;
  exception when others then v := 'ERR ' || sqlerrm; end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;

-- ── the list and the scheduler ──
select is((select string_agg(coalesce(l.job, c.jobname), ', ' order by coalesce(l.job, c.jobname) collate "C")
             from public.scheduled_jobs() l full join (select * from cron.job where jobname like 'deskilo-%') c on c.jobname = l.job
            where l.job is null or c.jobname is null or l.schedule <> c.schedule or btrim(l.command, E' ;\n') <> btrim(c.command, E' ;\n')), null,
  'the list has every job as the scheduler has it: a migration that schedules, changes or ends one states scheduled_jobs() again');
select is((select string_agg(l.job, ', ' order by l.job collate "C") from public.scheduled_jobs() l where public.job_interval(l.schedule) is null), null,
  'the time between two runs is read from every schedule: a new shape needs its line in job_interval');
select is((select string_agg(coalesce(public.job_interval(s)::text, '-'), ' ' order by n)
             from unnest(array['* * * * *', '*/5 * * * *', '7 * * * *', '15 6 * * *', '0 8 * * 1', '0 0 1 * *', '30 seconds', '*/0 * * * *']) with ordinality u(s, n)),
  '00:01:00 00:05:00 01:00:00 1 day - - - -', 'a minute, five, an hour, a day; another shape is not guessed');
select cmp_ok((select sum(extract(epoch from interval '2 days') / extract(epoch from public.job_interval(l.schedule))) from public.scheduled_jobs() l), '<=',
  public.job_history_bound()::numeric, 'the runs that are read cover two days of every job: more jobs need a higher job_history_bound');
select is((select string_agg(l.job, ', ' order by l.job collate "C") from public.scheduled_jobs() l
            where l.secret is distinct from (
              select substring(p.prosrc from 'name = ''(deskilo_[a-z_]+)''') from pg_proc p
               where p.pronamespace = 'public'::regnamespace and p.prosrc like '%not_configured%'
                 and l.command ~ ('public\.' || p.proname || '\('))), null,
  'a job that calls a function outside the database names the secret it needs, and no other names one');
select is((select string_agg(k.name, ', ' order by k.name collate "C")
             from (select distinct m[1] as name from pg_proc p, regexp_matches(p.prosrc, 'maintenance_run_keep\(''([a-z-]+)''', 'g') m
                    where p.pronamespace = 'public'::regnamespace) k
            where not exists (select 1 from public.scheduled_jobs() l where k.name = any (coalesce(l.records, array[substr(l.job, 9)])))), null,
  'every record a job keeps is read for its job');

-- ── nothing ran yet ──
delete from cron.job_run_details;
delete from public.maintenance_runs;
delete from public.push_config;
select is(pg_temp.those('never_ran') || ' ' || pg_temp.those('not_set_up'), (select string_agg(j, ' ' order by s, j collate "C")
    from (select substr(l.job, 9) as j, l.secret is not null as s from public.scheduled_jobs() l) x),
  'a new installation: no job ran, none is late, and those without their secret are not set up');
select is(public.jobs_state(pg_temp.t(), 0) - 'jobs', '{"scheduler": true, "history_since": null}', 'there is a scheduler, and it has no history');

-- ── late ──
do $$ begin perform pg_temp.ran('session-offers', interval '1 minute 50 seconds'); end $$;
select is(pg_temp.those('late'), null, 'the scheduler has not been running for twice the time of any job: none is late');
do $$ begin perform pg_temp.ran('session-offers', interval '3 minutes'); end $$;
select ok(pg_temp.those('late') like '%session-notices%' and pg_temp.those('late') not like '%einvoice-sweep%' and pg_temp.those('late') not like '%payment-reminders%',
  'after three minutes a job of every minute that never ran is late, one of five minutes and a daily one are not');
select is(pg_temp.state('session-offers'), 'fine', 'one that ran within twice its time is fine');
do $$ begin perform pg_temp.ran('session-offers', interval '47 hours'); end $$;
select is(pg_temp.state('payment-reminders') || ' ' || pg_temp.state('stock-cycle-counts'), 'never_ran late', 'after 47 hours a daily job is not late yet, an hourly one is');
do $$ begin perform pg_temp.ran('session-offers', interval '49 hours'); perform pg_temp.ran('payment-reminders', interval '49 hours'); end $$;
select is(pg_temp.state('payment-reminders') || ' ' || pg_temp.state('billing-invoices'), 'late late', 'after 49 hours it is, whether it ran before or never');
do $$ begin perform pg_temp.ran('payment-reminders', interval '47 hours'); end $$;
select is(pg_temp.state('payment-reminders'), 'fine', 'a daily job that ran 47 hours ago is not late');
do $$ begin
  begin
    perform cron.unschedule('deskilo-billing-invoices');
    perform cron.schedule('deskilo-billing-invoices', '40 6 * * *', 'select public.sweep_billing_invoices()');
  exception when division_by_zero then null; end;
end $$;
select is(pg_temp.state('billing-invoices'), 'never_ran', 'a job that was scheduled after that history is new and has missed nothing');
do $$ begin
  begin perform cron.schedule('deskilo-expense-schedules', '20 6 * * 1', 'select public.sweep_expense_schedules()'); exception when division_by_zero then null; end;
end $$;
select is(pg_temp.state('expense-schedules'), 'never_ran', 'a schedule that cannot be read is never late');

-- ── failed as a whole ──
do $$ begin
  perform pg_temp.ran('payment-reminders', interval '6 hours', 'failed', 'ERROR:  duplicate key value violates unique constraint "x" DETAIL: Key (name)=(Jane Doe) already exists.');
end $$;
select is(pg_temp.job('payment-reminders') ->> 'state' || ' ' || (pg_temp.job('payment-reminders') ->> 'failed_reason'), 'failed broken_rule', 'a run that failed as a whole is failed, with a word for the reason');
select is((pg_temp.job('payment-reminders') ->> 'last_run')::timestamptz || ' ' || (pg_temp.job('payment-reminders') ->> 'last_success')::timestamptz || ' '
          || (pg_temp.job('payment-reminders') ->> 'failed_at')::timestamptz,
          (pg_temp.t() - interval '6 hours') || ' ' || (pg_temp.t() - interval '47 hours') || ' ' || (pg_temp.t() - interval '6 hours'), 'with when it ran, when it last went well and when it failed');
select ok(public.jobs_state(pg_temp.t(), 100)::text !~ 'Jane|duplicate', 'the message of the error, which can name a person, is not in the answer');
do $$ begin perform pg_temp.ran('payment-reminders', interval '1 hour', 'running', null); end $$;
select is(pg_temp.state('payment-reminders'), 'failed', 'a run that has not ended yet does not take the failure away');
do $$ begin perform pg_temp.ran('payment-reminders', interval '30 minutes'); end $$;
select is(pg_temp.state('payment-reminders'), 'fine', 'one that went well does');
select is((select string_agg(public.job_failure_reason(m), ' ' order by n) from unnest(array['server restarted', 'job startup timeout', 'connection failed',
            'ERROR:  canceling statement due to statement timeout', 'ERROR:  deadlock detected', 'ERROR:  permission denied for table x',
            'ERROR:  null value in column "x" violates not-null constraint', 'ERROR:  division by zero', null]) with ordinality u(m, n)),
  'server_restarted not_started not_started cut_off met_another_run not_allowed broken_rule other other', 'the reason is a word');

-- ── what is done, and what is stuck ──
insert into public.maintenance_runs (job, started_at, finished_at, counts, failures) values
  ('payment-reminders', pg_temp.t() - interval '5 days', pg_temp.t() - interval '4 days', '{"done": 9}', '[{"item": "invoice:old", "reason": "other", "since": "2030-12-27T00:00:00Z"}]'),
  ('payment-reminders', pg_temp.t() - interval '3 days', pg_temp.t() - interval '1 hour', '{"done": 7, "failed": 0}', '[]');
select is((select (j ->> 'done') || ' ' || (j ->> 'stuck') || ' ' || (j ->> 'done_since')::timestamptz from pg_temp.job('payment-reminders') j),
  '7 0 ' || (pg_temp.t() - interval '3 days'), 'the latest record says what was done and since when; what was stuck before it is not');
insert into public.maintenance_runs (job, started_at, finished_at, counts, failures) values
  ('membership-fact-reconcile', pg_temp.t() - interval '2 hours', pg_temp.t(), '{"done": 2, "failed": 1}', '[{"item": "membership:m1", "reason": "refused", "since": "2030-12-30T00:00:00Z"}]'),
  ('membership-fact-drain', pg_temp.t() - interval '1 hour', pg_temp.t(), '{"done": 3, "failed": 2}',
   '[{"item": "membership_fact:f2", "reason": "broken_rule", "since": "2030-12-31T00:00:00Z"}, {"item": "person:p1", "reason": "other", "since": "2030-12-29T00:00:00Z"}]');
do $$ begin perform pg_temp.ran('membership-fact-tick', interval '30 seconds'); end $$;
select is((select concat_ws(' ', j ->> 'state', j ->> 'done', j ->> 'stuck', (j ->> 'stuck_since')::timestamptz at time zone 'UTC') from pg_temp.job('membership-fact-tick') j),
  'stuck 5 3 2030-12-29 00:00:00', 'a job of two records counts both, and what is stuck since the first of them');
select is((select string_agg((i ->> 'kind') || '/' || (i ->> 'id') || '/' || (i ->> 'reason'), ' ') from jsonb_array_elements(pg_temp.job('membership-fact-tick') -> 'items') i),
  'person/p1/other membership/m1/refused membership_fact/f2/broken_rule', 'each stuck one by its kind, its id and a word, the oldest first');
select is(jsonb_array_length(pg_temp.job('membership-fact-tick', 2) -> 'items') || ' ' || (pg_temp.job('membership-fact-tick', 2) ->> 'stuck') || ' '
          || (pg_temp.job('membership-fact-tick', 0) -> 'items')::text, '2 3 []', 'no more are named than asked for, and all are counted');
insert into public.maintenance_runs (job, started_at, finished_at, counts, failures) values
  ('invoice-originals-sweep', pg_temp.t() - interval '8 hours', pg_temp.t() - interval '8 hours', '{"candidates": 2, "removed": 0}',
   '[{"item": "w/b/1.pdf", "reason": "report_only"}, {"item": "w/b/2.pdf", "reason": "report_only"}]');
do $$ begin perform pg_temp.ran('invoice-originals-sweep', interval '8 hours'); end $$;
select is((select concat_ws(' ', j ->> 'state', j ->> 'found', j ->> 'stuck', j -> 'items') from pg_temp.job('invoice-originals-sweep') j), 'not_set_up 2 0 []',
  'files that were found and left in place are found, not stuck');
insert into public.maintenance_runs (job, started_at, finished_at, counts, failures) values
  ('invoice-originals-sweep', pg_temp.t() - interval '7 hours', pg_temp.t() - interval '7 hours', '{"candidates": 2, "removed": 1}', '[{"item": "w/b/2.pdf", "reason": "not_removed"}]');
select is((select concat_ws(' ', j ->> 'state', j ->> 'done', j ->> 'stuck', j -> 'items' -> 0 ->> 'kind', j -> 'items' -> 0 ->> 'id') from pg_temp.job('invoice-originals-sweep') j),
  'stuck 1 1 file w/b/2.pdf', 'one that could not be removed is stuck, since that run');

-- ── not set up, switched off, not scheduled ──
do $$ begin perform pg_temp.ran('settlement-poll', interval '20 minutes'); end $$;
insert into public.push_config (id, functions_url, anon_key) values (true, 'https://a.example.org/functions/v1', 'anon');
select is(pg_temp.state('settlement-poll'), 'not_set_up', 'the address alone is not enough');
do $$ begin perform vault.create_secret('a-long-value-of-the-secret', 'deskilo_settlement_poll_secret'); end $$;
select is(pg_temp.state('settlement-poll'), 'fine', 'with the address and the secret it is set up');
select ok(public.jobs_state(pg_temp.t(), 100)::text !~ 'a-long-value|deskilo_settlement', 'neither the secret nor its name is in the answer');
do $$ begin perform cron.alter_job((select jobid from cron.job where jobname = 'deskilo-session-offers'), active := false); end $$;
select is(pg_temp.state('session-offers'), 'off', 'a job that is switched off says so');
do $$ begin perform cron.unschedule('deskilo-member-terms'); end $$;
select is(pg_temp.those('missing'), 'member-terms', 'one that is not in the scheduler says so');
-- the line the handbook gives to whoever switched the scheduler on after the installation
do $$ begin
  perform cron.schedule(j.job, j.schedule, j.command) from public.scheduled_jobs() j where not exists (select 1 from cron.job c where c.jobname = j.job);
end $$;
select is(pg_temp.those('missing'), null, 'the line of the handbook schedules what is missing');
do $$ begin perform cron.schedule('deskilo-of-a-newer-version', '* * * * *', 'select 1'); perform cron.schedule('somebody-elses', '* * * * *', 'select 1'); end $$;
select ok(pg_temp.job('of-a-newer-version') is not null and public.jobs_state(pg_temp.t(), 0)::text !~ 'somebody', 'a job of the installation that is not on the list is shown, a job of somebody else is not');

-- ── who may read ──
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'jobs-' || n || '@deskilo.test', '', now(), now(), now() from generate_series(1, 2) n;
insert into public.platform_admins (user_id) values (pg_temp.u(1));
select is(jsonb_array_length(pg_temp.page(1)::jsonb -> 'jobs'), (select count(*)::int + 1 from public.scheduled_jobs()), 'the operator reads every job');
select ok(pg_temp.page(2) like 'ERR%operator%', 'nobody else does');
select ok(pg_temp.page(1, '{"client_id": "assistant"}') like 'ERR%operator%', 'an assistant of the operator does not');
select is((select string_agg(p.proname || ':' || r, ' ' order by p.proname collate "C", r collate "C") from pg_proc p, unnest(array['anon', 'authenticated']) r
            where p.pronamespace = 'public'::regnamespace and has_function_privilege(r, p.oid, 'execute')
              and p.proname in ('instance_jobs_v1', 'jobs_state', 'scheduled_jobs', 'job_interval', 'job_failure_reason', 'job_history_bound', 'jobs_without_scheduler')),
  'instance_jobs_v1:authenticated', 'only the function of the page can be called from outside');

-- ── the history is found over its index: rows for some weeks, far more than are read ──
insert into cron.job_run_details (jobid, runid, username, status, start_time)
select -1, nextval('pg_temp.runs'), current_user, 'succeeded', pg_temp.t() - interval '9 days' from generate_series(1, 400000);
-- A server has figures of this table from its own upkeep. Here they can be older than the rows: with figures from a nearly empty
-- table Postgres expects a handful of rows and reads the whole table.
analyze cron.job_run_details;
select cmp_ok((select reltuples from pg_class where oid = 'cron.job_run_details'::regclass)::int, '>=', 300000, 'Postgres has figures of the filled table');
create function pg_temp.plan_of_the_history() returns text language plpgsql as $f$
declare v_line text; v_all text := '';
begin
  for v_line in execute 'explain select d.runid, d.status from cron.job_run_details d order by d.runid desc limit ' || public.job_history_bound() loop
    v_all := v_all || v_line || E'\n';
  end loop;
  return v_all;
end $f$;
select ok(pg_temp.plan_of_the_history() ~ 'Index Scan Backward' and pg_temp.plan_of_the_history() !~ 'Seq Scan|Sort', 'the newest runs are read backwards over the index on runid, not out of the whole table')
  || case when pg_temp.plan_of_the_history() ~ 'Seq Scan|Sort' then E'\n' || diag(pg_temp.plan_of_the_history()) else '' end;

-- ── no scheduler ──
select is((select concat_ws(' ', a ->> 'scheduler', (select string_agg(distinct x ->> 'state', ' ') from jsonb_array_elements(a -> 'jobs') x),
                                 (select string_agg(substr(x ->> 'job', 9), ' ') from jsonb_array_elements(a -> 'jobs') x where (x ->> 'by_app')::boolean))
             from public.jobs_without_scheduler() a),
  'false no_scheduler billing-invoices expense-schedules member-terms payment-reminders', 'without a scheduler no job runs by itself, and four are done when somebody opens Finances');
create function pg_temp.scheduler_taken_away() returns boolean language plpgsql as $f$
begin
  drop extension pg_cron cascade;
  return true;
exception when insufficient_privilege or dependent_objects_still_exist then return false; end $f$;
create temp table taken as select pg_temp.scheduler_taken_away() as away;
-- the role of a hosted database may not take the extension away; there the answer above is all that can be asked
select case when (select away from taken) then is(pg_temp.page(1)::jsonb, public.jobs_without_scheduler(), 'a database without the scheduler answers the page, without an error')
            else skip('this role may not take the scheduler away') end;

select * from finish();
rollback;
