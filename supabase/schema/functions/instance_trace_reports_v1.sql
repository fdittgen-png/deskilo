-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.instance_trace_reports_v1(p_limit integer, p_before timestamp with time zone DEFAULT NULL::timestamp with time zone, p_number text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
