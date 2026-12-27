-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.lease_places_json(p_lease_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('kind', p.kind, 'id', p.place_id, 'name', x.names[cardinality(x.names)],
      'path', coalesce(to_jsonb(x.names), '[]'), 'from', p.covered_from, 'to', p.covered_to)
      order by x.spot collate "C" nulls last, p.place_id, p.covered_from), '[]')
    from public.lease_places p cross join lateral public.lease_place_spot(p.workspace_id, p.kind, p.place_id) x
   where p.lease_id = p_lease_id;
$function$
