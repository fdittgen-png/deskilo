CREATE OR REPLACE FUNCTION public.retention_rule(p_workspace_id uuid, p_class text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me public.members := public.my_active_member(p_workspace_id);
begin
  return public.retention_rule_for(p_workspace_id, p_class);
end;
$function$
