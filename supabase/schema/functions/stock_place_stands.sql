-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_place_stands(p_location_id uuid, OUT kind text, OUT id uuid, OUT given_by uuid)
 RETURNS SETOF record
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with recursive up as (
    select l.id, l.parent_id, l.stands_kind, l.stands_id, 0 as hops from public.stock_locations l where l.id = p_location_id
    union all
    select p.id, p.parent_id, p.stands_kind, p.stands_id, up.hops + 1
      from up join public.stock_locations p on p.id = up.parent_id
     where up.stands_id is null and up.hops < 1000
  )
  select up.stands_kind, up.stands_id, up.id from up where up.stands_id is not null
$function$
