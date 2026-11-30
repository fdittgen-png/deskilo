CREATE OR REPLACE FUNCTION public.rights_controller(p_workspace_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select auth.uid() is not null
     and (public.is_owner_of(p_workspace_id)
          or public.has_permission(p_workspace_id, 'viewPersonalData')
          or public.has_permission(p_workspace_id, 'managePrivacy'));
$function$
