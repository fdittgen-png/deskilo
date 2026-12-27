-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- An error report says which reading or which server function failed. The web app shortens the names of its classes, so
-- the kind of a failure alone ("provider/minified:ci") leads nowhere.
--
--   trace_reports.source        the name the program gives that part, or empty. Letters, digits, underscore and dot, at
--                               most 80: no address, no sentence and no key of a record fits.
--   submit_trace_report_v1      takes the name as its last argument, empty by default, so an app that does not know it
--                               calls the function as before. The function with seven arguments goes: with both, a call
--                               with seven would fit two functions and be refused.
--   instance_trace_reports_v1   answers the name with each report.
--
-- Who may send and read, the hourly budget, the size cap and the retention stay as they are.

-- audience: all row readers (nobody reads the table itself; the operator reads it through instance_trace_reports_v1)
alter table public.trace_reports add column if not exists source text
  constraint trace_reports_source_check check (source ~ '^[A-Za-z0-9_.]{1,80}$');

drop function if exists public.submit_trace_report_v1(text, text, integer, text, text, text, text);
-- restates 0956: the name joins the report
create or replace function public.submit_trace_report_v1(
  p_device_id text,
  p_app_version text,
  p_schema_version integer,
  p_platform text,
  p_failure_type text,
  p_failure_code text,
  p_stack text,
  p_source text default null
) returns text language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_per_hour integer := (public.setting_value(null, 'trace.reports_per_hour') #>> '{}')::integer;
  v_max_bytes integer := (public.setting_value(null, 'trace.report_max_bytes') #>> '{}')::integer;
  v_keep_days integer := (public.setting_value(null, 'trace.report_retention_days') #>> '{}')::integer;
  v_recent integer;
  -- A name of the program or nothing: whatever else was sent is left out, and the report is still taken.
  v_source text := case when p_source ~ '^[A-Za-z0-9_.]{1,80}$' then p_source end;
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
       || coalesce(p_failure_code, '') || coalesce(v_source, '') || coalesce(p_stack, '')) > v_max_bytes then
    return 'too_large';
  end if;
  -- One person's reports are counted one at a time: two at once never both slip under the budget.
  perform pg_advisory_xact_lock(hashtextextended('trace_reports:' || auth.uid()::text, 0));
  select count(*) into v_recent from public.trace_reports
   where created_by_user = auth.uid() and reported_at > now() - make_interval(hours => 1);
  if v_recent >= v_per_hour then
    return 'rate_limited';
  end if;
  delete from public.trace_reports where reported_at < now() - make_interval(days => v_keep_days);
  insert into public.trace_reports (device_id, app_version, schema_version, platform, failure_type, failure_code, source, stack)
  values (p_device_id, p_app_version, p_schema_version, p_platform, p_failure_type, nullif(p_failure_code, ''),
          v_source, coalesce(p_stack, ''));
  return 'stored';
end;
$fn$;
revoke execute on function public.submit_trace_report_v1(text, text, integer, text, text, text, text, text) from public, anon;
grant execute on function public.submit_trace_report_v1(text, text, integer, text, text, text, text, text) to authenticated;

-- restates 0956: the name joins the answer
create or replace function public.instance_trace_reports_v1(p_limit integer, p_before timestamptz default null)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  perform public.instance_operator_require(false);
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', r.id, 'reported_at', r.reported_at, 'device_id', r.device_id,
             'app_version', r.app_version, 'schema_version', r.schema_version, 'platform', r.platform,
             'failure_type', r.failure_type, 'failure_code', r.failure_code, 'source', r.source,
             'stack', r.stack)
           order by r.reported_at desc)
      from (select * from public.trace_reports
             where p_before is null or reported_at < p_before
             order by reported_at desc
             limit greatest(coalesce(p_limit, 1), 1)) r), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.instance_trace_reports_v1(integer, timestamptz) from public, anon;
grant execute on function public.instance_trace_reports_v1(integer, timestamptz) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1432);
