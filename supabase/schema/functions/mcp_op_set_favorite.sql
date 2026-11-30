CREATE OR REPLACE FUNCTION public.mcp_op_set_favorite(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.mcp_outcome('completed', public.mcp_place_feedback_write(c.workspace_id, c.operation, p_args));
$function$
