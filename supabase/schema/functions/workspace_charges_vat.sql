CREATE OR REPLACE FUNCTION public.workspace_charges_vat(p_workspace_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from public.workspaces
    where id = p_workspace_id and vat_regime = 'vat_registered');
$function$
