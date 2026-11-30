CREATE OR REPLACE FUNCTION public.mcp_outcome(p_status text, p_data jsonb DEFAULT NULL::jsonb, p_code text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('status', p_status, 'data', p_data, 'code', p_code);
$function$
