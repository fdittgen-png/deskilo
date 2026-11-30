CREATE OR REPLACE FUNCTION public.mcp_target_create_invitations(p_workspace_id uuid, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v jsonb;
begin
  perform public.mcp_setup_target_guard(p_workspace_id, p_args, array['workspace_id', 'request_id',
    'first_name', 'last_name']);
  v := public.setup_invitation_plan(p_workspace_id, p_args);
  return jsonb_build_object('kind', 'invitation', 'changes', v->'changes', 'revision', v->>'revision');
end;
$function$
