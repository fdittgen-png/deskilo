-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_delivery_line_back(p_line goods_delivery_lines)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select round(p_line.quantity * coalesce(min(g.back / g.gone), 0), 6)
    from (select sum(m.quantity) as gone, sum(b.back) as back
            from public.goods_delivery_movements gm
            join public.stock_movements m on m.workspace_id = gm.workspace_id and m.id = gm.movement_id
           cross join lateral (
             select coalesce(sum(r.quantity - coalesce((select sum(c.quantity) from public.stock_reversals c
                      where c.workspace_id = r.workspace_id and c.source_movement_id = r.movement_id), 0)), 0) as back
               from public.stock_reversals r where r.workspace_id = m.workspace_id and r.source_movement_id = m.id) b
           where gm.workspace_id = p_line.workspace_id and gm.delivery_line_id = p_line.id
           group by m.item_id, m.variant_id) g;
$function$
