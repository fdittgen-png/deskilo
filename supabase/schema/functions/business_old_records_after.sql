-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_old_records_after(p_from timestamp with time zone, p_least integer DEFAULT 0)
 RETURNS timestamp with time zone
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select p_from + make_interval(days => greatest((public.setting_value(null, 'instance.old_records_days') #>> '{}')::integer, p_least))
$function$
