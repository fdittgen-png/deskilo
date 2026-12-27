-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_places_standing_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_me uuid;
begin
  perform public.stock_page_reader(p_workspace_id, 1);
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  return coalesce((
    with stands as materialized (
      select l.id as place_id, s.kind, s.id, s.given_by
        from public.stock_locations l cross join lateral public.stock_place_stands(l.id) s
       where l.workspace_id = p_workspace_id
    ), names as materialized (
      -- each place of the plan is looked up and judged once, however much is kept there
      select d.kind, d.id, x.names, x.seen from (select distinct s.kind, s.id from stands s) d
        cross join lateral public.place_path_seen(p_workspace_id, v_me, d.kind, d.id) x
    )
    select jsonb_agg(jsonb_build_object('place_id', s.place_id, 'given_by', s.given_by)
                     || case when n.seen then jsonb_build_object('kind', s.kind, 'id', s.id, 'names', n.names)
                             else jsonb_build_object('hidden', true) end
                     order by s.place_id)
      from stands s join names n on n.kind = s.kind and n.id = s.id), '[]'::jsonb);
end;
$function$
