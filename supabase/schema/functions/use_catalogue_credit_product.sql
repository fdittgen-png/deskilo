-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.use_catalogue_credit_product(p_credit member_credits)
 RETURNS uuid
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(
    (select p.id from public.session_entitlement_products p
      where p.workspace_id = p_credit.workspace_id and p.legacy ->> 'table' = 'credit_products'
        and p.legacy ->> 'id' = p_credit.product_id::text),
    public.use_catalogue_put_product(p_credit.workspace_id,
      jsonb_build_object('table', 'credit_products', 'id', 'source:' || p_credit.source),
      jsonb_build_object('kind', 'session_pass', 'name', p_credit.source, 'unit', 'half_day', 'sessions', 500,
        'active', false, 'validity_rule', 'none')))
$function$
