-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_again_room(p_workspace_id uuid, p_movement_id uuid)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with sale as materialized (
    select gl.id, gl.line_id, gl.quantity, d.source_kind, d.source_id, m.item_id, m.variant_id
      from public.goods_delivery_movements gm
      join public.stock_movements m on m.workspace_id = gm.workspace_id and m.id = gm.movement_id
      join public.goods_delivery_lines gl on gl.workspace_id = gm.workspace_id and gl.id = gm.delivery_line_id
      join public.goods_deliveries d on d.workspace_id = gl.workspace_id and d.id = gl.delivery_id
     where gm.workspace_id = p_workspace_id and gm.movement_id = public.goods_first_left(p_workspace_id, p_movement_id) limit 1
  ), part as materialized (
    select s.*, a.order_id, a.purchase_line_id, a.accepted
      from sale s cross join lateral public.goods_again_accepted(p_workspace_id, s.source_kind, s.source_id, s.line_id) a
  ), room as (
    select g.gone, g.again, round((
             (select coalesce(sum((e ->> 'quantity')::numeric), 0) from public.interworkspace_deliveries t cross join lateral jsonb_array_elements(t.lines) e
               where t.order_id = p.order_id and e ->> 'line' = p.purchase_line_id::text)
             - p.accepted
             - (select coalesce(sum(public.goods_delivery_line_again(o) + coalesce((
                         select sum(c.quantity) from public.goods_again_credited c join public.invoices n on n.id = c.credit_invoice_id
                          where c.workspace_id = o.workspace_id and c.delivery_line_id = o.id and n.voided_at is null), 0)), 0)
                  from public.interworkspace_deliveries t join public.goods_delivery_lines o on o.workspace_id = p_workspace_id and o.delivery_id = t.delivery_id
                 where t.order_id = p.order_id and o.line_id = p.line_id and o.id <> p.id)
           ) * g.gone / p.quantity - g.again, 6) as quantity
      from part p cross join lateral (
        select sum(m.quantity) as gone, sum(public.goods_movement_again(m.workspace_id, m.id)) as again
          from public.goods_delivery_movements gm join public.stock_movements m on m.workspace_id = gm.workspace_id and m.id = gm.movement_id
         where gm.workspace_id = p_workspace_id and gm.delivery_line_id = p.id and m.item_id = p.item_id and m.variant_id is not distinct from p.variant_id) g
  )
  select case when r.quantity > 0 and r.quantity < r.gone - r.again and public.goods_again_whole(p_workspace_id, p_movement_id) then 0 else r.quantity end from room r;
$function$
