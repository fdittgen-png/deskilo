-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_tracks_of(p_workspace_id uuid, p_movements uuid[])
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((
    select jsonb_agg(x.t order by x.o, x.k)
      from (select min(m.line_no * 10000 + m.part) o, l.id::text k,
                   jsonb_strip_nulls(jsonb_build_object(
                     'kind', 'lot', 'lot_id', l.id,
                     'code', coalesce(nullif(l.lot_code, ''), l.label_code),
                     'label_code', l.label_code, 'expires_on', l.expires_on,
                     'quantity', trim_scale(sum(m.quantity))::text)) t
              from public.stock_movements m
              join public.stock_lots l on l.id = m.lot_id and l.workspace_id = p_workspace_id
             where m.workspace_id = p_workspace_id and m.id = any (coalesce(p_movements, array[]::uuid[]))
               -- a cost lot of an untracked item has no code: it is no track ID, and is never frozen as one
               and coalesce(nullif(l.lot_code, ''), l.label_code) is not null
             group by l.id) x), '[]'::jsonb)
  || case when public.feature_effective(p_workspace_id, 'stockTags') then coalesce((
    select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('kind', 'piece', 'piece_id', z.id, 'code', z.code, 'lot_id', z.lot_id))
                     order by z.code nulls last, z.id)
      from (select u.id, u.lot_id,
                   (select g.code from public.stock_tags g where g.workspace_id = p_workspace_id and g.piece_id = u.id
                     order by (g.state = 'active') desc, g.created_datetime desc limit 1) code
              from public.stock_movement_units mu
              join public.stock_tagged_units u on u.id = mu.unit_id and u.workspace_id = p_workspace_id
             where mu.workspace_id = p_workspace_id and mu.movement_id = any (coalesce(p_movements, array[]::uuid[]))
             group by u.id, u.lot_id) z), '[]'::jsonb)
    else '[]'::jsonb end
$function$
