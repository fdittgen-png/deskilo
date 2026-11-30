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
