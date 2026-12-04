-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_entitlement_snapshot(p_product session_entitlement_products)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('kind', p_product.kind, 'name', p_product.name, 'sessions', p_product.sessions,
    'quota_period', p_product.quota_period, 'quota', p_product.quota, 'validity_days', p_product.validity_days,
    'category_ids', to_jsonb(p_product.category_ids), 'revision', p_product.revision)
$function$
