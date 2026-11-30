-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.template_price_outcome(p_tpl workspace_templates, p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('prices', case
    when p_tpl.plan_prices = '{}'::jsonb then 'none'
    when p_tpl.plan_prices->>'currency' = (select upper(currency_code) from public.workspaces where id = p_workspace_id)
      then 'applied'
    else 'currency_mismatch' end);
$function$
