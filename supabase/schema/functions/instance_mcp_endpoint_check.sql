CREATE OR REPLACE FUNCTION public.instance_mcp_endpoint_check()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.instance_operator_require(false);
  return public.mcp_endpoint_probe_settle();
end;
$function$
