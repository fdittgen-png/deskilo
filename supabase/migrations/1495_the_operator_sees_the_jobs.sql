-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- Whoever runs the installation reads what its jobs do: when each ran last, whether that went well, what it did, which records
-- are stuck and since when, and which jobs are late, switched off, not scheduled or not set up.
--
-- Nothing changes in what a job does or when. One function reads the scheduler of the database (cron.job, cron.job_run_details)
-- and the record of the jobs (maintenance_runs); the page Diagnostics and the check of the installation ask the same one. A
-- database without a scheduler gets the list of what then does not run by itself. An app of the last release calls none of this.

-- ── 1. the jobs this version of the installation has ────────────────────────────────────────────────────────────────
-- A migration that schedules, changes or ends a job states this list again; 1502_the_operator_sees_the_jobs.sql compares it
-- with the scheduler and test/lint/every_job_is_judged_test.dart with the migrations.
create function public.scheduled_jobs()
returns table(job text, schedule text, command text, records text[], secret text, by_app boolean)
language sql immutable set search_path = public as $function$
  values
    ('deskilo-payment-reminders', '15 6 * * *', $job$select public.sweep_payment_reminders()$job$, null::text[], null::text, true),
    ('deskilo-expense-schedules', '20 6 * * *', $job$select public.sweep_expense_schedules()$job$, null, null, true),
    ('deskilo-billing-invoices', '40 6 * * *', $job$select public.sweep_billing_invoices()$job$, null, null, true),
    ('deskilo-field-answer-holds', '40 3 * * *', $job$select public.purge_expired_field_answer_holds()$job$, null, null, false),
    ('deskilo-reminder-reconcile', '17 * * * *', $job$select public.reconcile_reminder_attempts()$job$, null, null, false),
    ('deskilo-identity-status-drain', '* * * * *', $job$select public.identity_status_drain()$job$, null, null, false),
    ('deskilo-membership-fact-tick', '* * * * *', $job$select public.membership_fact_reconcile(); select public.membership_fact_drain()$job$, array['membership-fact-reconcile', 'membership-fact-drain'], null, false),
    ('deskilo-federation-retention', '17 * * * *', $job$select public.federation_retention_purge()$job$, null, null, false),
    ('deskilo-membership-snapshot-tick', '* * * * *', $job$select public.membership_snapshot_issue(); select public.membership_snapshot_drain()$job$, array['membership-snapshot-drain'], null, false),
    ('deskilo-settlement-poll', '23 * * * *', $job$select public.settlement_poll_tick()$job$, null, 'deskilo_settlement_poll_secret', false),
    ('deskilo-member-terms', '30 6 * * *', $job$select public.apply_due_member_term_changes()$job$, null, null, true),
    ('deskilo-payment-reconcile', '41 * * * *', $job$select public.payment_reconciliation_tick()$job$, null, 'deskilo_payment_reconcile_secret', false),
    ('deskilo-invoice-originals-sweep', '17 3 * * *', $job$select public.maintenance_tick('invoice-originals-sweep')$job$, null, 'deskilo_maintenance_secret', false),
    ('deskilo-einvoice-sweep', '*/5 * * * *', $job$select public.einvoice_sweep()$job$, null, null, false),
    ('deskilo-stock-cycle-counts', '7 * * * *', $job$select public.stock_cycle_counts_due()$job$, null, null, false),
    ('deskilo-identity-status-reissue', '* * * * *', $job$select public.identity_status_reissue()$job$, null, null, false),
    ('deskilo-counter-journal-sign', '* * * * *', $job$select public.counter_journal_sign_tick()$job$, null, 'deskilo_counter_journal_secret', false),
    ('deskilo-sessions-ahead', '17 * * * *', $job$select public.session_generate_ahead()$job$, null, null, false),
    ('deskilo-session-offers', '* * * * *', $job$select public.session_offers_tick()$job$, null, null, false),
    ('deskilo-session-attendance', '*/5 * * * *', $job$select public.session_attendance_close_tick()$job$, null, null, false),
    ('deskilo-session-notices', '* * * * *', $job$select public.session_notices_dispatch()$job$, null, null, false),
    ('deskilo-session-deposit-holds', '* * * * *', $job$select public.session_deposit_holds_tick()$job$, null, null, false),
    ('deskilo-class-purchase-holds', '* * * * *', $job$select public.session_place_purchase_holds_tick()$job$, null, null, false),
    ('deskilo-session-join-requests', '* * * * *', $job$select public.session_join_requests_lapse_tick()$job$, null, null, false),
    ('deskilo-session-room-hire', '23 * * * *', $job$select public.session_room_hire_bill_tick()$job$, null, null, false),
    ('deskilo-trace-timings-retention', '50 3 * * *', $job$select public.trace_timings_purge()$job$, null, null, false),
    ('deskilo-einvoice-receive', '13 * * * *', $job$select public.einvoice_receive_tick()$job$, null, 'deskilo_einvoice_receive_secret', false),
    ('deskilo-take-on-values', '20 4 * * *', $job$select public.take_on_values_purge()$job$, null, null, false),
    ('deskilo-whatsapp-group-marks', '35 4 * * *', $job$select public.whatsapp_group_marks_purge()$job$, null, null, false),
    ('deskilo-business-outbox', '* * * * *', $job$select public.business_outbox_tick()$job$, null, 'deskilo_business_outbox_secret', false),
    ('deskilo-remote-link-secrets', '43 3 * * *', $job$select public.remote_link_secrets_purge()$job$, null, null, false)
$function$;
revoke execute on function public.scheduled_jobs() from public, anon, authenticated;
comment on function public.scheduled_jobs() is
  'The jobs this version of the installation has. job, schedule, command: as cron.schedule takes them. records: the names of its rows in maintenance_runs where that is not the job without deskilo-. secret: the name of the Vault secret without which the job calls no function. by_app: whether the app does the same work when somebody opens Finances.';

-- ── 2. how often a job runs ─────────────────────────────────────────────────────────────────────────────────────────
create function public.job_interval(p_schedule text)
returns interval language sql immutable set search_path = public as $function$
  select case
    when p_schedule = '* * * * *' then make_interval(mins => 1)
    when p_schedule ~ '^\*/[1-9][0-9]? \* \* \* \*$' then make_interval(mins => substring(p_schedule from '^\*/([0-9]+)')::integer)
    when p_schedule ~ '^[0-9]{1,2} \* \* \* \*$' then make_interval(hours => 1)
    when p_schedule ~ '^[0-9]{1,2} [0-9]{1,2} \* \* \*$' then make_interval(days => 1) end
$function$;
revoke execute on function public.job_interval(text) from public, anon, authenticated;
comment on function public.job_interval(text) is
  'The time between two runs of a schedule: every minute, every so many minutes, once an hour, once a day. Null for a schedule of another shape, and such a job is never called late.';

-- ── 3. why a run failed as a whole ──────────────────────────────────────────────────────────────────────────────────
-- The scheduler keeps the message of the error and no code. The message can hold data of a business, so it goes no further
-- than here: the page gets one of these words.
create function public.job_failure_reason(p_message text)
returns text language sql immutable set search_path = public as $function$
  select case
    when p_message ~* 'server restarted' then 'server_restarted'
    when p_message ~* '(job startup timeout|connection failed|connection lost|could not (fork|start|connect))' then 'not_started'
    when p_message ~* '(canceling|cancelled|canceled|terminating connection)' then 'cut_off'
    when p_message ~* '(deadlock detected|could not serialize access|could not obtain lock)' then 'met_another_run'
    when p_message ~* 'permission denied' then 'not_allowed'
    when p_message ~* 'violates .* constraint' then 'broken_rule'
    else 'other' end
$function$;
revoke execute on function public.job_failure_reason(text) from public, anon, authenticated;
comment on function public.job_failure_reason(text) is
  'A word for the message the scheduler kept of a failed run: server_restarted, not_started, cut_off, met_another_run, not_allowed, broken_rule or other.';

-- How many of the newest runs are read. cron.job_run_details has an index on runid alone and grows by one row per run, about
-- 17,000 a day with the jobs of today and nothing takes the old ones away; the test holds that this many cover two days of
-- every job, so that a daily one that was missed once is seen.
create function public.job_history_bound()
returns integer language sql immutable set search_path = public as $function$ select 60000 $function$;
revoke execute on function public.job_history_bound() from public, anon, authenticated;
comment on function public.job_history_bound() is
  'How many of the newest runs in cron.job_run_details are read to say when each job ran: more than two days of all jobs.';

-- ── 4. the state of the jobs ────────────────────────────────────────────────────────────────────────────────────────
-- What a database without a scheduler answers: every job, that none runs by itself, and which work the app does instead.
create function public.jobs_without_scheduler()
returns jsonb language sql immutable set search_path = public as $function$
  select jsonb_build_object('scheduler', false, 'history_since', null, 'jobs', jsonb_agg(
           jsonb_build_object('job', l.job, 'schedule', l.schedule, 'state', 'no_scheduler', 'by_app', l.by_app)
           order by l.job collate "C"))
    from public.scheduled_jobs() l
$function$;
revoke execute on function public.jobs_without_scheduler() from public, anon, authenticated;
comment on function public.jobs_without_scheduler() is
  'The answer of jobs_state where the database has no scheduler: every job with the state no_scheduler, and by_app for the work the app does when somebody opens Finances.';

create function public.jobs_state(p_now timestamptz, p_items integer)
returns jsonb language plpgsql stable security definer set search_path = public as $function$
declare
  v_address boolean;
  v_answer jsonb;
begin
  -- the tables of the scheduler are named below this line only, so a database without them never looks for them
  if to_regclass('cron.job') is null or to_regclass('cron.job_run_details') is null then
    return public.jobs_without_scheduler();
  end if;
  select exists (select 1 from public.push_config c where c.id and c.functions_url is not null) into v_address;
  with recent as materialized (
    -- the newest runs, found backwards over the index on runid
    select d.runid, d.jobid, d.status, coalesce(d.start_time, d.end_time) as at, age(d.xmin) as age,
           case when d.status = 'failed' then left(d.return_message, 300) end as message
      from cron.job_run_details d
     order by d.runid desc
     limit public.job_history_bound()
  ), listed as (
    select coalesce(l.job, c.jobname) as job, coalesce(c.schedule, l.schedule) as schedule, public.job_interval(c.schedule) as every,
           c.jobid, coalesce(c.active, false) as active, age(c.xmin) as age, l.secret, coalesce(l.by_app, false) as by_app,
           coalesce(l.records, array[regexp_replace(coalesce(l.job, c.jobname), '^deskilo-', '')]) as records
      from public.scheduled_jobs() l
      full join (select j.jobid, j.jobname, j.schedule, j.active, j.xmin from cron.job j where j.jobname like 'deskilo-%') c
        on c.jobname = l.job
  ), ran as (
    select r.jobid, max(r.at) as last_run, max(r.at) filter (where r.status = 'succeeded') as last_success
      from recent r group by r.jobid
  ), ended as (
    select distinct on (r.jobid) r.jobid, r.status from recent r where r.status in ('succeeded', 'failed') order by r.jobid, r.runid desc
  ), failed as (
    select distinct on (r.jobid) r.jobid, r.at, public.job_failure_reason(r.message) as reason
      from recent r where r.status = 'failed' order by r.jobid, r.runid desc
  ), standing as (
    -- for each interval the newest run that is older than twice that time: a job whose line in cron.job was written after it is
    -- new or was just switched on, and has not missed anything yet
    select e.every, min(r.age) as age
      from (select distinct l.every from listed l where l.every is not null) e
      join recent r on r.at < p_now - 2 * e.every
     group by e.every
  ), latest as (
    select l.job, r.started_at, r.finished_at, coalesce(r.counts ->> 'done', r.counts ->> 'removed')::bigint as done, r.failures
      from listed l
      cross join lateral unnest(l.records) n(name)
      cross join lateral (select m.started_at, m.finished_at, m.counts, m.failures from public.maintenance_runs m
                           where m.job = n.name order by m.finished_at desc limit 1) r
  ), named as (
    select t.job, f ->> 'item' as item, f ->> 'reason' as reason, coalesce((f ->> 'since')::timestamptz, t.started_at) as since
      from latest t cross join lateral jsonb_array_elements(t.failures) f
  ), stuck as (
    -- the sweep of files names what it found and left in place with report_only: that is no failure
    select n.job, count(*) filter (where n.reason = 'report_only') as found, count(*) filter (where n.reason <> 'report_only') as stuck,
           min(n.since) filter (where n.reason <> 'report_only') as since
      from named n group by n.job
  ), items as (
    select x.job, jsonb_agg(jsonb_build_object(
             'kind', case when position(':' in x.item) > 0 then split_part(x.item, ':', 1) else 'file' end,
             'id', case when position(':' in x.item) > 0 then substr(x.item, position(':' in x.item) + 1) else x.item end,
             'reason', x.reason, 'since', x.since) order by x.n) as items
      from (select n.*, row_number() over (partition by n.job order by n.since, n.item collate "C") as n
              from named n where n.reason <> 'report_only') x
     where x.n <= p_items
     group by x.job
  ), done as (
    select t.job, sum(t.done) as done, min(t.started_at) as since, max(t.finished_at) as until from latest t group by t.job
  ), judged as (
    select l.*, r.last_run, r.last_success, f.at as failed_at, f.reason as failed_reason, e.status as ended,
           d.done, d.since as done_since, d.until as done_until, coalesce(k.found, 0) as found, coalesce(k.stuck, 0) as stuck,
           k.since as stuck_since, coalesce(i.items, '[]'::jsonb) as items,
           l.active and l.age >= s.age and coalesce(r.last_run < p_now - 2 * l.every, true) as late,
           l.secret is not null and not (v_address and exists (
             select 1 from vault.decrypted_secrets v where v.name = l.secret and nullif(v.decrypted_secret, '') is not null)) as unset
      from listed l
      left join ran r on r.jobid = l.jobid
      left join ended e on e.jobid = l.jobid
      left join failed f on f.jobid = l.jobid
      left join standing s on s.every = l.every
      left join done d on d.job = l.job
      left join stuck k on k.job = l.job
      left join items i on i.job = l.job
  )
  select jsonb_build_object('scheduler', true, 'history_since', (select min(r.at) from recent r), 'jobs', coalesce(jsonb_agg(
           jsonb_build_object(
             'job', j.job, 'schedule', j.schedule, 'by_app', j.by_app,
             -- the first that holds: what stops the whole job stands before what one record of it has
             'state', case when j.jobid is null then 'missing' when not j.active then 'off' when j.ended = 'failed' then 'failed'
                           when j.late then 'late' when j.stuck > 0 then 'stuck' when j.unset then 'not_set_up'
                           when j.last_run is null then 'never_ran' else 'fine' end,
             'last_run', j.last_run, 'last_success', j.last_success, 'failed_at', j.failed_at, 'failed_reason', j.failed_reason,
             'done', j.done, 'done_since', j.done_since, 'done_until', j.done_until,
             'found', j.found, 'stuck', j.stuck, 'stuck_since', j.stuck_since, 'items', j.items)
           order by j.job collate "C"), '[]'::jsonb))
    into v_answer
    from judged j;
  return v_answer;
end;
$function$;
revoke execute on function public.jobs_state(timestamptz, integer) from public, anon, authenticated;
comment on function public.jobs_state(timestamptz, integer) is
  'What the jobs of the installation did, at the time given: scheduler, history_since (the oldest run that was read), and for each job its schedule, state (missing, off, failed, late, stuck, not_set_up, never_ran, fine, or no_scheduler), the times of its last run, its last success and its last failure with a reason word, what it did (done, with the time from which it counts), found (files the sweep named and left in place) and the records that are stuck, with at most the given number of them by kind and id. No name, no amount, no message of an error, no secret. The check of the installation asks it with no items.';

-- ── 5. the page ─────────────────────────────────────────────────────────────────────────────────────────────────────
create function public.instance_jobs_v1()
returns jsonb language plpgsql stable security definer set search_path = public as $function$
begin
  perform public.instance_operator_require(false);
  return public.jobs_state(now(), 100);
end;
$function$;
revoke execute on function public.instance_jobs_v1() from public, anon;
grant execute on function public.instance_jobs_v1() to authenticated;
comment on function public.instance_jobs_v1() is
  'The jobs of the installation for its operator, on the page Diagnostics: jobs_state now, with the first 100 stuck records of each job. Refused to everybody else and to an assistant.';

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1495);
