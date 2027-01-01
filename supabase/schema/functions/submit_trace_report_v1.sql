-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.submit_trace_report_v1(p_device_id text, p_app_version text, p_schema_version integer, p_platform text, p_failure_type text, p_failure_code text, p_stack text, p_source text DEFAULT NULL::text, p_number text DEFAULT NULL::text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
