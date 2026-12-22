-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.time_zone_name_exact(p_name text)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO 'public'
 SET "TimeZone" TO 'UTC'
AS $function$
begin
  perform set_config('TimeZone', p_name, true);
  return current_setting('TimeZone') = p_name;
exception when invalid_parameter_value then
  return false;
end;
$function$
