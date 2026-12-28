-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_delivery_tracking(p_workspace_id uuid, p_source_kind text, p_source_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_object_agg(z.line_id, z.entries), '{}'::jsonb)
    from (select gl.line_id, jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
                   'delivery_id', d.id,
                   'delivered_on', coalesce(d.delivered_on,
                      (d.delivered_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date),
                   'lot', nullif(l.lot_code, ''), 'expires_on', l.expires_on, 'piece_id', mu.unit_id,
                   'tag', (select g.code from public.stock_tags g where g.piece_id = mu.unit_id
                            order by (g.state = 'active') desc, g.retired_at desc nulls last limit 1),
                   'quantity', case when mu.unit_id is not null then '1' else trim_scale(m.quantity - public.goods_movement_again(m.workspace_id, m.id))::text end,
                   'unit', s.inventory_unit))
                 order by d.delivered_on, d.delivered_at, d.id, l.expires_on nulls last, l.lot_code, m.id, mu.unit_id) as entries
            from public.goods_delivery_chain(p_workspace_id, p_source_kind, p_source_id) c
            join public.goods_deliveries d on d.workspace_id = p_workspace_id and d.source_kind = c.kind and d.source_id = c.id
            join public.workspaces w on w.id = d.workspace_id
            join public.goods_delivery_lines gl on gl.workspace_id = d.workspace_id and gl.delivery_id = d.id
            join public.goods_delivery_movements gm on gm.delivery_line_id = gl.id
            join public.stock_movements m on m.id = gm.movement_id
            join public.services s on s.id = m.item_id
            left join public.stock_lots l on l.id = m.lot_id
            left join public.stock_movement_units mu on mu.movement_id = m.id
           where case when mu.unit_id is null then m.lot_id is not null and m.quantity > public.goods_movement_again(m.workspace_id, m.id)
                      else not exists (select 1 from public.stock_reversals r
                             join public.stock_movement_units b on b.movement_id = r.movement_id and b.unit_id = mu.unit_id
                            where r.workspace_id = m.workspace_id and r.source_movement_id = m.id and r.goods_again
                              and not exists (select 1 from public.stock_reversals c
                                     where c.workspace_id = r.workspace_id and c.source_movement_id = r.movement_id)) end
           group by gl.line_id) z
$function$
