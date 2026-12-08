-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_sale_movements(p_workspace_id uuid, p_invoice_id uuid)
 RETURNS TABLE(movement_id uuid, invoice_line_id uuid)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select x.id, x.invoice_line_id
    from public.stock_movements x
   where x.workspace_id = p_workspace_id and x.invoice_id = p_invoice_id
     and x.reason = 'sale' and x.invoice_line_id is not null
  union
  select gm.movement_id, gl.line_id
    from public.customer_quote_conversions c
    join public.goods_deliveries d on d.workspace_id = c.workspace_id and d.source_kind = 'quote' and d.source_id = c.quote_id
    join public.goods_delivery_lines gl on gl.workspace_id = d.workspace_id and gl.delivery_id = d.id
    join public.goods_delivery_movements gm on gm.workspace_id = gl.workspace_id and gm.delivery_line_id = gl.id
   where c.workspace_id = p_workspace_id and c.invoice_id = p_invoice_id
  union
  select gm.movement_id, gl.line_id
    from public.customer_order_invoicings i
    join public.goods_deliveries d on d.workspace_id = i.workspace_id and d.source_kind = 'order' and d.source_id = i.order_id
    join public.goods_delivery_lines gl on gl.workspace_id = d.workspace_id and gl.delivery_id = d.id
    join public.goods_delivery_movements gm on gm.workspace_id = gl.workspace_id and gm.delivery_line_id = gl.id
   where i.workspace_id = p_workspace_id and i.invoice_id = p_invoice_id;
$function$
