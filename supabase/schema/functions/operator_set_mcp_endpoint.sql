CREATE OR REPLACE FUNCTION public.operator_set_mcp_endpoint(p_url text)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.mcp_set_endpoint_internal(p_url, 'operator');
$function$
