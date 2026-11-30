CREATE OR REPLACE FUNCTION public.workspace_today(p_workspace_id uuid)
 RETURNS date
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select (now() at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date
    from public.workspaces w where w.id = p_workspace_id
$function$
