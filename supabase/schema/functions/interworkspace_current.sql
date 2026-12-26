-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_current(p_order interworkspace_orders)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select case p_order.origin
    when 'quote' then exists (select 1 from public.customer_quotes q join public.customer_quote_revisions r on r.quote_id = q.id
      where q.id = p_order.quote_id and q.status = 'sent' and r.status = 'sent' and r.superseded_at is null and r.revision = p_order.document_revision
        and not exists (select 1 from public.customer_quote_revisions d where d.quote_id = q.id and d.status = 'draft'))
    when 'sales_order' then exists (select 1 from public.customer_orders o join public.customer_order_revisions r on r.order_id = o.id
      where o.id = p_order.sales_order_id and o.status = 'confirmed' and r.status = 'confirmed' and r.superseded_at is null
        and r.revision = p_order.document_revision)
    else exists (select 1 from public.purchase_orders o where o.id = p_order.purchase_order_id and o.state = 'sent') end;
$function$
