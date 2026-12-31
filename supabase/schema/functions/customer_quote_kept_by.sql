-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_quote_kept_by(p_quote customer_quotes)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select f.found from (
    select 1 as rank, jsonb_build_object('reason', 'invoice', 'invoice_id', i.id, 'number', i.number) as found
      from public.customer_quote_conversions c join public.invoices i on i.id = c.invoice_id where c.quote_id = p_quote.id
    union all
    select 1, jsonb_build_object('reason', 'invoice', 'invoice_id', i.id, 'number', i.number)
      from public.standalone_invoice_drafts d join public.invoices i on i.id = d.issued_invoice_id
     where d.origin_quote_id = p_quote.id and d.status = 'issued'
    union all
    select 2, jsonb_build_object('reason', 'order', 'order_id', o.id, 'reference', o.reference)
      from public.customer_orders o where o.origin_quote_id = p_quote.id and o.status <> 'cancelled'
    union all
    -- asked or paid, on the quote or on the order that was cancelled since; credited in full it stands no longer
    select 3, jsonb_build_object('reason', 'deposit', 'invoice_id', i.id, 'number', i.number)
      from public.order_deposits_standing(
             (select o.id from public.customer_orders o where o.origin_quote_id = p_quote.id), p_quote.id) d
      join public.invoices i on i.id = d.invoice_id
    union all
    -- goods handed over from the quote itself that did not all come back
    select 4, jsonb_build_object('reason', 'delivery', 'delivery_id', d.id)
      from public.goods_deliveries d
     where d.workspace_id = p_quote.workspace_id and d.source_kind = 'quote' and d.source_id = p_quote.id
       and (select bool_and(gl.quantity <= public.goods_delivery_line_again(gl)) from public.goods_delivery_lines gl
             where gl.workspace_id = d.workspace_id and gl.delivery_id = d.id) is not true
    union all
    select 5, jsonb_build_object('reason', 'service', 'fulfilment_id', s.id)
      from public.service_fulfilments s
     where s.workspace_id = p_quote.workspace_id and s.source_kind = 'quote' and s.source_id = p_quote.id and s.state <> 'cancelled'
    union all
    -- the linked business that accepted the quote holds an order of its own; its number is that business's to tell
    select 6, jsonb_build_object('reason', 'partner_order')
      from public.interworkspace_orders l join public.purchase_orders p on p.id = l.purchase_order_id
     where l.workspace_id = p_quote.workspace_id and l.quote_id = p_quote.id and p.state <> 'cancelled'
    union all
    select 7, jsonb_build_object('reason', 'draft')
      from public.standalone_invoice_drafts d
     where (d.origin_quote_id = p_quote.id or d.deposit_quote_id = p_quote.id) and d.status = 'draft'
  ) f order by f.rank limit 1
$function$
