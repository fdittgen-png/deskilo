CREATE OR REPLACE FUNCTION public.bi_views_team_writer(p_workspace_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select public.has_permission(p_workspace_id, 'viewAnalytics')
     and (public.has_permission(p_workspace_id, 'workspaceSettings')
          or public.has_permission(p_workspace_id, 'designDocuments'));
$function$
