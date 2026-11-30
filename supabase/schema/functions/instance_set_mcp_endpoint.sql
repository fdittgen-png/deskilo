CREATE OR REPLACE FUNCTION public.instance_set_mcp_endpoint(p_url text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.instance_operator_require(true);
  return public.mcp_set_endpoint_internal(p_url, 'instance:' || auth.uid());
end;
$function$
