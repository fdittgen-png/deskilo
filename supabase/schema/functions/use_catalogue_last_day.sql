-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.use_catalogue_last_day(p_end timestamp with time zone, p_tz text)
 RETURNS date
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select (p_end at time zone p_tz)::date - ((p_end at time zone p_tz)::time = time '00:00')::int
$function$
