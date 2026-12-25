-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_delivered(p_workspace_id uuid, p_source_kind text, p_source_id uuid)
 RETURNS TABLE(line_id uuid, delivered numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select gl.line_id, sum(gl.quantity)
    from public.goods_delivery_chain(p_workspace_id, p_source_kind, p_source_id) c
    join public.goods_deliveries d on d.workspace_id = p_workspace_id and d.source_kind = c.kind and d.source_id = c.id
    join public.goods_delivery_lines gl on gl.workspace_id = d.workspace_id and gl.delivery_id = d.id
   group by gl.line_id
$function$
