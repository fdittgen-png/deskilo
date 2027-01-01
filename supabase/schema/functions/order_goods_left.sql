-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.order_goods_left(p_order_id uuid)
 RETURNS TABLE(line_id text, item_id uuid, unit text, quantity_left numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select e ->> 'line_id', nullif(e ->> 'item_id', '')::uuid, nullif(e #>> '{unit,code}', ''),
         case when exists (
                select 1 from public.customer_order_invoicings i
                  join public.stock_movements x on x.workspace_id = i.workspace_id and x.invoice_id = i.invoice_id
                 where i.workspace_id = o.workspace_id and i.order_id = o.id
                   and x.invoice_line_id::text = e ->> 'line_id' and x.reason = 'sale'
                   and not exists (select 1 from public.goods_delivery_movements gm where gm.movement_id = x.id))
              then 0
              else greatest((e ->> 'quantity')::numeric - coalesce(g.delivered, 0) - coalesce(a.quantity, 0), 0) end
    from public.customer_orders o
    join public.customer_order_revisions r on r.order_id = o.id and r.status = 'confirmed' and r.superseded_at is null
   cross join lateral jsonb_array_elements(r.lines) e
    left join lateral public.goods_delivered(o.workspace_id, 'order', o.id) g on g.line_id::text = e ->> 'line_id'
    left join lateral public.goods_credited_ahead(o.workspace_id, 'order', o.id) a on a.line_id = e ->> 'line_id'
   where o.id = p_order_id and e ->> 'supply' = 'goods';
$function$
