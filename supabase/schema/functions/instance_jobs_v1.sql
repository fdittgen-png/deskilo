-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.instance_jobs_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
