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
    'net_cents', (select sum(round(l.quantity * l.unit_price_cents))::bigint from public.purchase_order_lines l where l.order_id = p_order.id),
    'lines', (select jsonb_agg(jsonb_build_object('id', l.id, 'description', l.description, 'quantity', trim_scale(l.quantity)::text,
        'unit', case when l.unit <> '' then jsonb_build_object('code', l.unit, 'label', coalesce(
          (select u.label from public.workspace_units u where u.workspace_id = l.workspace_id and u.code = l.unit), l.unit)) end,
        'unit_price_cents', l.unit_price_cents,
        'article_code', (select m.article_ref from public.supplier_item_mappings m
           where m.workspace_id = l.workspace_id and m.supplier_id = p_order.supplier_id and m.item_id = l.service_id and m.active
           order by (m.variant_id is null) desc, m.preferred desc, m.article_ref limit 1)) order by l.line_no)
      from public.purchase_order_lines l where l.order_id = p_order.id)))
    from public.workspaces w where w.id = p_order.workspace_id;
$function$
