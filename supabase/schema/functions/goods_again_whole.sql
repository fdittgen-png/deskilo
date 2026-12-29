-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_again_whole(p_workspace_id uuid, p_movement_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (
    select 1 from public.goods_delivery_movements gm
      join public.goods_delivery_lines gl on gl.workspace_id = gm.workspace_id and gl.id = gm.delivery_line_id
      join public.goods_deliveries d on d.workspace_id = gl.workspace_id and d.id = gl.delivery_id
     cross join lateral jsonb_array_elements(public.goods_delivery_source_lines(p_workspace_id, d.source_kind, d.source_id)) x
     where gm.workspace_id = p_workspace_id and gm.movement_id = public.goods_first_left(p_workspace_id, p_movement_id)
       and x #>> '{commercial,line_id}' = gl.line_id::text and jsonb_typeof(x #> '{stock,units}') = 'array');
$function$
