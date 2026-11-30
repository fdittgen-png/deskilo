CREATE OR REPLACE FUNCTION public.set_dunning_rules(p_workspace_id uuid, p_rules jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not (public.has_permission(p_workspace_id, 'workspaceSettings') or public.has_permission(p_workspace_id, 'manageBilling')) then
    raise exception 'not allowed to change the workspace settings';
  end if;
  update public.workspaces set dunning_rules = coalesce(p_rules, '{}'::jsonb)
    where id = p_workspace_id;
end;
$function$
