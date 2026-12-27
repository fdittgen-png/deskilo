-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_places_standing_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform public.stock_page_reader(p_workspace_id, 1);
  return coalesce((
    with stands as materialized (
      select l.id as place_id, s.kind, s.id, s.given_by
        from public.stock_locations l cross join lateral public.stock_place_stands(l.id) s
       where l.workspace_id = p_workspace_id
    ), names as materialized (
      -- each place of the plan is looked up once, however much is kept there
      select d.kind, d.id, x.names from (select distinct s.kind, s.id from stands s) d
        cross join lateral (select jsonb_agg(p.name order by p.depth) as names
                              from public.place_path(p_workspace_id, d.kind, d.id, null) p) x
    )
    select jsonb_agg(jsonb_build_object('place_id', s.place_id, 'kind', s.kind, 'id', s.id, 'names', n.names, 'given_by', s.given_by)
                     order by s.place_id)
      from stands s join names n on n.kind = s.kind and n.id = s.id), '[]'::jsonb);
end;
$function$
