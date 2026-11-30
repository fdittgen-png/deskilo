CREATE OR REPLACE FUNCTION public.mcp_request_outcome(p_result jsonb)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case when coalesce((p_result->>'pending')::boolean, false) then 'pending_validation' else 'completed' end;
$function$
