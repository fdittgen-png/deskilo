-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_old_records_departure(p_main uuid)
 RETURNS business_departures
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select d from public.business_departures d
   where d.business_id = p_main and d.released_at is not null and d.ended_at is null and d.copied_at is not null and d.copy_print is not null
     and public.business_moved_away(p_main)
$function$
