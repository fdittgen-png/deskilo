-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.trace_timings_purge()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_keep_days integer := (public.setting_value(null, 'trace.timings_retention_days') #>> '{}')::integer;
  v_deleted integer;
begin
  delete from public.trace_timings where reported_at < now() - make_interval(days => v_keep_days);
  get diagnostics v_deleted = row_count;
  return v_deleted;
end;
$function$
