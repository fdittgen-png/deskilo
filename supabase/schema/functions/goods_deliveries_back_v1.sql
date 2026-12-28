-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_deliveries_back_v1(p_workspace_id uuid, p_delivery_ids uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform public.command_actor(p_workspace_id,
    case when public.has_permission(p_workspace_id, 'issueInvoices') then 'issueInvoices' else 'viewFinances' end,
    null, 'not allowed to read the deliveries', null, null);
  return coalesce((select jsonb_agg(jsonb_build_object('delivery_id', gl.delivery_id, 'line_id', gl.line_id,
             'again', trim_scale(public.goods_delivery_line_again(gl))::text,
             'movements', (select coalesce(jsonb_agg(gm.movement_id order by gm.movement_id), '[]') from public.goods_delivery_movements gm
                            where gm.workspace_id = gl.workspace_id and gm.delivery_line_id = gl.id)) order by gl.delivery_id, gl.line_id)
      from public.goods_delivery_lines gl
     where gl.workspace_id = p_workspace_id and gl.delivery_id = any (p_delivery_ids)), '[]');
end;
$function$
