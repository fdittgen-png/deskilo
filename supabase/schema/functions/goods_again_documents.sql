-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_again_documents(p_workspace_id uuid, p_source_kind text, p_source_id uuid)
 RETURNS TABLE(kind text, id uuid)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with orders as (
    select o.id from public.customer_orders o
     where o.workspace_id = p_workspace_id
       and (p_source_kind = 'order' and o.id = p_source_id or p_source_kind = 'quote' and o.origin_quote_id = p_source_id
            or p_source_kind = 'invoice' and o.id in (select i.order_id from public.customer_order_invoicings i
                 where i.workspace_id = p_workspace_id and i.invoice_id = p_source_id))
  )
  select 'order', o.id from orders o
  union select 'invoice', p_source_id where p_source_kind = 'invoice'
  union select 'invoice', i.invoice_id from public.customer_order_invoicings i
   where i.workspace_id = p_workspace_id and i.order_id in (select o.id from orders o)
  union select 'invoice', c.invoice_id from public.customer_quote_conversions c
   where p_source_kind = 'quote' and c.workspace_id = p_workspace_id and c.quote_id = p_source_id;
$function$
