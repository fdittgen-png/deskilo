CREATE OR REPLACE FUNCTION public.stock_initialized(p_workspace_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select w.stock_initialized_at is not null from public.workspaces w where w.id = p_workspace_id), false)
$function$
