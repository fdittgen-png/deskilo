CREATE OR REPLACE FUNCTION public.mcp_op_list_pending_validations(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.mcp_read_outcome(c, p_args);
$function$
