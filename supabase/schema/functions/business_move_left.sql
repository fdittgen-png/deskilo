-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_left(p_left jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(e -> 'place' order by e ->> 'place'), '[]') from jsonb_array_elements(p_left) e
   where not exists (select 1 from public.business_departures d where d.place_id::text = e ->> 'place' and d.business_id::text = e ->> 'business'
                       and (d.released_at is not null or d.ended_how = 'handed_back'))
$function$
