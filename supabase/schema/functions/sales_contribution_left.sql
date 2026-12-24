-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sales_contribution_left(p_workspace_id uuid, p_quote_id uuid, p_order_id uuid)
 RETURNS TABLE(line_id text, quantity numeric, known numeric, cost numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with chain (kind, id) as (
    select 'quote', p_quote_id where p_quote_id is not null
    union select 'order', p_order_id where p_order_id is not null
    union select 'invoice', c.invoice_id from public.customer_quote_conversions c
     where c.workspace_id = p_workspace_id and c.quote_id = p_quote_id
    union select 'invoice', i.invoice_id from public.customer_order_invoicings i
     where i.workspace_id = p_workspace_id and i.order_id = p_order_id
  ), moved as (
    select gl.line_id::text as line_id, m.quantity, m.lot_id
      from chain c
      join public.goods_deliveries d on d.workspace_id = p_workspace_id and d.source_kind = c.kind and d.source_id = c.id
      join public.goods_delivery_lines gl on gl.workspace_id = d.workspace_id and gl.delivery_id = d.id
      join public.goods_delivery_movements gm on gm.workspace_id = gl.workspace_id and gm.delivery_line_id = gl.id
      join public.stock_movements m on m.id = gm.movement_id
    union all
    select m.invoice_line_id::text, m.quantity, m.lot_id
      from chain c
      join public.stock_movements m on m.workspace_id = p_workspace_id and m.invoice_id = c.id and m.reason = 'sale'
     where c.kind = 'invoice' and m.invoice_line_id is not null
       and not exists (select 1 from public.goods_delivery_movements gm where gm.movement_id = m.id)
  )
  select m.line_id, sum(m.quantity), coalesce(sum(m.quantity) filter (where l.id is not null), 0),
         coalesce(sum(m.quantity * l.total_cost_minor / l.quantity_received), 0)
    from moved m
    left join public.stock_lots l on l.id = m.lot_id and l.workspace_id = p_workspace_id and l.cost_state = 'known'
   group by m.line_id;
$function$
