-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_site_of(p_location_id uuid)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with recursive up as (
    select l.id, l.parent_id from public.stock_locations l where l.id = p_location_id
    union all
    select p.id, p.parent_id from public.stock_locations p join up on p.id = up.parent_id
  )
  select up.id from up where up.parent_id is null limit 1
$function$
