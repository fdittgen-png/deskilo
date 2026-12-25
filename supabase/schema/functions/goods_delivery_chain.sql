-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_delivery_chain(p_workspace_id uuid, p_source_kind text, p_source_id uuid)
 RETURNS TABLE(kind text, id uuid)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p_source_kind, p_source_id
  union select 'quote', c.quote_id from public.customer_quote_conversions c
   where p_source_kind = 'invoice' and c.workspace_id = p_workspace_id and c.invoice_id = p_source_id
  union select 'order', i.order_id from public.customer_order_invoicings i
   where p_source_kind = 'invoice' and i.workspace_id = p_workspace_id and i.invoice_id = p_source_id
  union select 'quote', o.origin_quote_id from public.customer_orders o
   where p_source_kind = 'order' and o.workspace_id = p_workspace_id and o.id = p_source_id and o.origin_quote_id is not null
  union select 'invoice', i.invoice_id from public.customer_order_invoicings i
   where p_source_kind = 'order' and i.workspace_id = p_workspace_id and i.order_id = p_source_id
$function$
