CREATE OR REPLACE FUNCTION public.workspace_default_vat_rate_id(p_workspace_id uuid)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select id from public.vat_rates
   where workspace_id = p_workspace_id and is_default and active
   limit 1;
$function$
