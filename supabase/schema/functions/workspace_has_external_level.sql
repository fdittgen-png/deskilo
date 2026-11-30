CREATE OR REPLACE FUNCTION public.workspace_has_external_level(p_workspace uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.is_member_of(p_workspace)
     and exists (select 1 from public.levels l where l.workspace_id = p_workspace and l.kind = 'external');
$function$
