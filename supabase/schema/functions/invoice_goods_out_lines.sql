-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_goods_out_lines(p_workspace_id uuid, p_invoice_id uuid)
 RETURNS TABLE(line_id text, line jsonb, quantity numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select l.e #>> '{commercial,line_id}', l.e, round(coalesce(d.quantity, (l.e #>> '{commercial,quantity}')::numeric) * p.share, 6)
    from public.invoices i
   cross join lateral jsonb_array_elements(i.lines) l (e)
   cross join lateral (
     select min(x.still / x.sold) as share, max(x.still) as most
       from (select sum(o.still_out) as still, sum(m.quantity) filter (where o.sale) as sold
               from public.invoice_goods_out(p_workspace_id, p_invoice_id) o
               join public.stock_movements m on m.workspace_id = p_workspace_id and m.id = o.movement_id
              where o.invoice_line_id::text = l.e #>> '{commercial,line_id}'
              group by m.item_id, m.variant_id) x) p
    -- on deliveries of their own, only what was delivered of the line has left
   cross join lateral (
     select sum(gl.quantity) as quantity from public.goods_delivery_lines gl
      where gl.workspace_id = p_workspace_id and gl.id in (
        select gm.delivery_line_id from public.invoice_goods_out(p_workspace_id, p_invoice_id) o
          join public.goods_delivery_movements gm on gm.workspace_id = p_workspace_id and gm.movement_id = o.movement_id
         where o.sale and o.invoice_line_id::text = l.e #>> '{commercial,line_id}')) d
   where i.id = p_invoice_id and i.workspace_id = p_workspace_id and l.e ->> 'supply' = 'goods' and p.most > 0;
$function$
