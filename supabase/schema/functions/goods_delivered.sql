-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_delivered(p_workspace_id uuid, p_source_kind text, p_source_id uuid)
 RETURNS TABLE(line_id uuid, delivered numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with chain (kind, id) as (
    select p_source_kind, p_source_id
    -- an invoice made from a quote counts what the quote delivered (the conversion keeps the line ids, 0828)
    union select 'quote', c.quote_id from public.customer_quote_conversions c
     where p_source_kind = 'invoice' and c.workspace_id = p_workspace_id and c.invoice_id = p_source_id
    -- an invoice made from an order counts what the order delivered (1122 keeps the line ids)
    union select 'order', i.order_id from public.customer_order_invoicings i
     where p_source_kind = 'invoice' and i.workspace_id = p_workspace_id and i.invoice_id = p_source_id
    -- an order counts what its quote delivered before it existed, and what its invoice delivered
    union select 'quote', o.origin_quote_id from public.customer_orders o
     where p_source_kind = 'order' and o.workspace_id = p_workspace_id and o.id = p_source_id and o.origin_quote_id is not null
    union select 'invoice', i.invoice_id from public.customer_order_invoicings i
     where p_source_kind = 'order' and i.workspace_id = p_workspace_id and i.order_id = p_source_id
  )
  select gl.line_id, sum(gl.quantity)
    from public.goods_delivery_lines gl
    join public.goods_deliveries d on d.workspace_id = gl.workspace_id and d.id = gl.delivery_id
    join chain c on c.kind = d.source_kind and c.id = d.source_id
   where gl.workspace_id = p_workspace_id
   group by gl.line_id;
$function$
