-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_line_goods(p_workspace_id uuid, p_invoice_id uuid, p_line text, p_quantity numeric)
 RETURNS TABLE(sent numeric, again_all numeric, gone_once numeric, again numeric, back numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with sold as materialized (
    select m.id, m.item_id, m.variant_id, m.quantity from public.invoice_sale_movements(p_workspace_id, p_invoice_id) sm
      join public.stock_movements m on m.workspace_id = p_workspace_id and m.id = sm.movement_id
     where sm.invoice_line_id::text = p_line
  ), delivered as (
    select sum(gl.quantity) as sent, coalesce(sum(public.goods_delivery_line_again(gl)), 0) as again
      from public.goods_delivery_lines gl
     where gl.workspace_id = p_workspace_id and gl.id in (
       select gm.delivery_line_id from public.goods_delivery_movements gm join sold s on s.id = gm.movement_id where gm.workspace_id = p_workspace_id)
  ), line as (
    -- goods that left with the invoice left whole
    select coalesce(d.sent, case when exists (select 1 from sold) then p_quantity else 0 end) as sent, d.again,
           least(d.again, greatest(p_quantity - (coalesce(d.sent, 0) - d.again), 0)) as open
      from delivered d
  )
  select l.sent, l.again, least(l.sent - l.again + l.open, p_quantity), l.open,
         coalesce((select max(round(c.back * l.sent / c.sold, 6)) from (
           select sum(s.quantity) as sold, sum((select coalesce(sum(b.quantity), 0) from public.goods_movement_back(p_workspace_id, s.id) b)) as back
             from sold s group by s.item_id, s.variant_id) c), 0) - l.again
    from line l;
$function$
