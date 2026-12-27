-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.lease_places_meet(p_workspace_id uuid, p_kinds text[], p_ids uuid[], p_other_kinds text[], p_other_ids uuid[])
 RETURNS TABLE(place_id uuid, other_id uuid, other_name text, within boolean, inner_ids uuid[])
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with named as materialized (
    select n.id, coalesce(x.ids, array[n.id]) as ids, x.names[cardinality(x.names)] as name
      from (select * from unnest(p_kinds, p_ids) as a(kind, id) union select * from unnest(p_other_kinds, p_other_ids) as b(kind, id)) n
     cross join lateral public.lease_place_spot(p_workspace_id, n.kind, n.id) x
  )
  select a.id, b.id, b.name, a.id = any(b.ids), case when a.id = any(b.ids) then b.ids else a.ids end
    from named a
    join named b on a.id = any(b.ids) or b.id = any(a.ids)
   where a.id = any(p_ids) and b.id = any(p_other_ids);
$function$
