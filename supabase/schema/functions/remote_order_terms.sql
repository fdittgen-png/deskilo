-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_order_terms(p_order purchase_orders)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select t.said || jsonb_strip_nulls(jsonb_build_object(
      'delivery', (select jsonb_build_object('name', c.card -> 'legal_name', 'street', c.card -> 'street', 'postal_code', c.card -> 'postal_code',
                          'city', c.card -> 'city', 'country', c.card -> 'country_code') from (select public.business_card_of(p_order.workspace_id) as card) c),
      'lines', (select jsonb_agg(public.interworkspace_variant_text(e) || jsonb_strip_nulls(jsonb_build_object('vat_rate_percent', trim_scale(l.vat_rate_percent)::text,
                          'buyer_code', public.interworkspace_seller_code(l.workspace_id, l.service_id, l.variant_id))) order by l.line_no)
                  from jsonb_array_elements(t.said -> 'lines') e join public.purchase_order_lines l on l.id = (e ->> 'id')::uuid)))
    from (select public.interworkspace_purchase_terms(p_order) as said) t
$function$
