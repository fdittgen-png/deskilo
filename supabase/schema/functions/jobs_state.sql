-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.jobs_state(p_now timestamp with time zone, p_items integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
