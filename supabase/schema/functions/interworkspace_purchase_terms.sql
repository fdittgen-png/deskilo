-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_purchase_terms(p_order purchase_orders)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_strip_nulls(jsonb_build_object('reference', coalesce(p_order.document_number, p_order.reference),
    'issued_on', (p_order.sent_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date, 'wanted_on', p_order.expected_on,
    'currency', p_order.currency,
    'net_cents', (select sum((public.purchase_order_line_amounts(l, l.quantity)).net)::bigint from public.purchase_order_lines l where l.order_id = p_order.id),
    'lines', (select jsonb_agg(jsonb_build_object('id', l.id, 'description', l.description, 'quantity', trim_scale(l.quantity)::text,
        'unit', case when l.unit <> '' then jsonb_build_object('code', l.unit, 'label', coalesce(
          (select u.label from public.workspace_units u where u.workspace_id = l.workspace_id and u.code = l.unit), l.unit)) end,
        'unit_price_cents', (public.purchase_order_line_amounts(l, 1)).net,
        'price_with_vat', case when l.price_gross then jsonb_build_object('cents', l.unit_price_cents, 'percent', trim_scale(l.vat_rate_percent)::text) end,
        'article_code', c.code, 'several_codes', case when c.several then true end,
        'variant', public.stock_variant_label(l.variant_id), 'code_of_item', case when c.of_item then true end) order by l.line_no)
      from public.purchase_order_lines l
     cross join lateral public.interworkspace_purchase_variant_code(l.workspace_id, p_order.supplier_id, l.service_id, l.variant_id) c
     where l.order_id = p_order.id)))
    from public.workspaces w where w.id = p_order.workspace_id;
$function$
