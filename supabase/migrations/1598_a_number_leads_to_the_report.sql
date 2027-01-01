-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- The number a person is shown with a failure leads the installation's operator to its report, and the failed run of a
-- scheduled job that a server function does has a number too, the one in that function's log.
--
--   trace_reports.support_number   the number the app showed: eight letters and digits, drawn at random, or empty.
--   submit_trace_report_v1         takes the number as its last argument, empty by default, so an app that does not know
--                                  it calls the function as before. The function with eight arguments goes: with both, a
--                                  call with eight would fit two functions and be refused.
--   instance_trace_reports_v1      answers the number with each report, and only the reports of one number when asked. A
--                                  number nobody was given is answered by an empty list.
--   maintenance_state              keeps of each scheduled job when its server function last failed, and the number.
--   scheduled_job_failed_v1        writes that; for the server functions only.
--   instance_jobs_v1               answers both with the job, for as long as error reports are kept.
--
-- Who may send and who may read, the hourly budget, the size cap and the retention stay as they are.

-- audience: all row readers (nobody reads the table itself; the operator reads it through instance_trace_reports_v1)
alter table public.trace_reports add column if not exists support_number text
  constraint trace_reports_support_number_check check (support_number ~ '^[a-z0-9]{8}$');
create index if not exists trace_reports_support_number_idx on public.trace_reports (support_number)
  where support_number is not null;

drop function if exists public.submit_trace_report_v1(text, text, integer, text, text, text, text, text);
-- restates 1432: the number joins the report
create or replace function public.submit_trace_report_v1(
  p_device_id text,
  p_app_version text,
  p_schema_version integer,
  p_platform text,
  p_failure_type text,
  p_failure_code text,
  p_stack text,
  p_source text default null,
  p_number text default null
) returns text language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_per_hour integer := (public.setting_value(null, 'trace.reports_per_hour') #>> '{}')::integer;
  v_max_bytes integer := (public.setting_value(null, 'trace.report_max_bytes') #>> '{}')::integer;
  v_keep_days integer := (public.setting_value(null, 'trace.report_retention_days') #>> '{}')::integer;
  v_recent integer;
  -- A name of the program or nothing: whatever else was sent is left out, and the report is still taken.
  v_source text := case when p_source ~ '^[A-Za-z0-9_.]{1,80}$' then p_source end;
  -- The number the person was shown, or nothing: a word of another shape is left out as well.
  v_number text := case when p_number ~ '^[a-z0-9]{8}$' then p_number end;
begin
  if auth.uid() is null then
    raise exception 'sign in to send an error report' using errcode = 'DKN01';
  end if;
  if public.mcp_is_delegated() then
    raise exception 'an assistant''s session sends no error report' using errcode = 'DKN01';
  end if;
  if p_device_id is null or p_device_id !~ '^[A-Za-z0-9_-]{8,64}$' then
    return 'malformed';
  end if;
  if octet_length(coalesce(p_app_version, '') || coalesce(p_platform, '') || coalesce(p_failure_type, '')
       || coalesce(p_failure_code, '') || coalesce(v_source, '') || coalesce(v_number, '') || coalesce(p_stack, '')) > v_max_bytes then
    return 'too_large';
  end if;
  -- One person's reports are counted one at a time: two at once never both slip under the budget.
  perform pg_advisory_xact_lock(hashtextextended('trace_reports:' || auth.uid()::text, 0));
  select count(*) into v_recent from public.trace_reports
   where created_by_user = auth.uid() and reported_at > now() - make_interval(hours => 1);  -- real time: the hour of the sending budget
  if v_recent >= v_per_hour then
    return 'rate_limited';
  end if;
  delete from public.trace_reports where reported_at < now() - make_interval(days => v_keep_days);  -- real time: how long a report is kept
  insert into public.trace_reports (device_id, app_version, schema_version, platform, failure_type, failure_code, source,
                                    support_number, stack)
  values (p_device_id, p_app_version, p_schema_version, p_platform, p_failure_type, nullif(p_failure_code, ''),
          v_source, v_number, coalesce(p_stack, ''));
  return 'stored';
end;
$fn$;
revoke execute on function public.submit_trace_report_v1(text, text, integer, text, text, text, text, text, text) from public, anon;
grant execute on function public.submit_trace_report_v1(text, text, integer, text, text, text, text, text, text) to authenticated;

drop function if exists public.instance_trace_reports_v1(integer, timestamptz);
-- restates 1432: the number joins the answer, and may be asked for
create or replace function public.instance_trace_reports_v1(
  p_limit integer,
  p_before timestamptz default null,
  p_number text default null
) returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  perform public.instance_operator_require(false);
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', r.id, 'reported_at', r.reported_at, 'device_id', r.device_id,
             'app_version', r.app_version, 'schema_version', r.schema_version, 'platform', r.platform,
             'failure_type', r.failure_type, 'failure_code', r.failure_code, 'source', r.source,
             'support_number', r.support_number, 'stack', r.stack)
           order by r.reported_at desc)
      from (select * from public.trace_reports
             where (p_before is null or reported_at < p_before)
               and (p_number is null or support_number = lower(btrim(p_number)))
             order by reported_at desc
             limit greatest(coalesce(p_limit, 1), 1)) r), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.instance_trace_reports_v1(integer, timestamptz, text) from public, anon;
grant execute on function public.instance_trace_reports_v1(integer, timestamptz, text) to authenticated;

-- audience: all row readers (nobody reads the table itself; the operator reads it through instance_jobs_v1)
alter table public.maintenance_state
  add column if not exists failed_at timestamptz,
  add column if not exists failure_number text
    constraint maintenance_state_failure_number_check check (failure_number ~ '^[a-z0-9]{8}$');
comment on column public.maintenance_state.failed_at is 'When the server function that does this job last failed.';
comment on column public.maintenance_state.failure_number is
  'The beginning of the id of that request, by which its line is found in the log of the server functions.';

-- The server function of a scheduled job failed: when, and the number of its line in the log. Nothing of the error.
create or replace function public.scheduled_job_failed_v1(p_job text, p_number text)
returns boolean language plpgsql volatile security definer set search_path = public as $fn$
begin
  if not exists (select 1 from public.scheduled_jobs() j where j.job = p_job) then
    return false;
  end if;
  insert into public.maintenance_state as s (job, failed_at, failure_number)
  values (regexp_replace(p_job, '^deskilo-', ''), now(),  -- real time: when the server function failed
          case when p_number ~ '^[a-z0-9]{8}$' then p_number end)
  on conflict (job) do update set failed_at = excluded.failed_at, failure_number = excluded.failure_number;
  return true;
end;
$fn$;
revoke execute on function public.scheduled_job_failed_v1(text, text) from public, anon, authenticated;
grant execute on function public.scheduled_job_failed_v1(text, text) to service_role;

-- restates 1495: each job also says when its server function last failed, and under which number
create or replace function public.instance_jobs_v1()
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_state jsonb;
  v_keep_days integer := (public.setting_value(null, 'trace.report_retention_days') #>> '{}')::integer;
begin
  perform public.instance_operator_require(false);
  v_state := public.jobs_state(now(), 100);  -- real time: the scheduler's runs
  return jsonb_set(v_state, '{jobs}', coalesce((
    select jsonb_agg(j.job || case when s.failed_at is null then '{}'::jsonb
                                  else jsonb_build_object('service_failed_at', s.failed_at, 'service_number', s.failure_number) end
                     order by j.n)
      from jsonb_array_elements(v_state -> 'jobs') with ordinality j(job, n)
      left join public.maintenance_state s
        on s.job = regexp_replace(j.job ->> 'job', '^deskilo-', '')
       and s.failed_at > now() - make_interval(days => v_keep_days)), '[]'::jsonb));  -- real time: as long as a report
end;
$fn$;
revoke execute on function public.instance_jobs_v1() from public, anon;
grant execute on function public.instance_jobs_v1() to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1598);
