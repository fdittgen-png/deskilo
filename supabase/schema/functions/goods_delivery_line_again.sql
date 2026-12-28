-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_delivery_line_again(p_line goods_delivery_lines)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select case when back.quantity = 0
                or (select public.goods_again_closed(d.workspace_id, d.source_kind, d.source_id) from public.goods_deliveries d
                     where d.workspace_id = p_line.workspace_id and d.id = p_line.delivery_id) = 'cancelled' then 0
              else greatest(back.quantity - coalesce((
                     select sum(c.quantity) from public.goods_again_credited c join public.invoices n on n.id = c.credit_invoice_id
                      where c.workspace_id = p_line.workspace_id and c.delivery_line_id = p_line.id and n.voided_at is null), 0), 0) end
    from (select round(p_line.quantity * coalesce(min(g.again / g.gone), 0), 6) as quantity
            from (select sum(m.quantity) as gone, sum(public.goods_movement_again(m.workspace_id, m.id)) as again
                    from public.goods_delivery_movements gm
                    join public.stock_movements m on m.workspace_id = gm.workspace_id and m.id = gm.movement_id
                   where gm.workspace_id = p_line.workspace_id and gm.delivery_line_id = p_line.id
                   group by m.item_id, m.variant_id) g) back;
$function$
