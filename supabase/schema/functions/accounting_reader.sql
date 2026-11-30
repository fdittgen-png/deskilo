CREATE OR REPLACE FUNCTION public.accounting_reader(p_workspace_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.is_owner_of(p_workspace_id)
      or p_workspace_id in (select public.workspaces_permitting(array['viewFinances', 'exportData', 'manageBilling']));
$function$
