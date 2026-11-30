CREATE OR REPLACE FUNCTION public.billing_grant_live(p_workspace uuid, p_subject uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select auth.uid() is not null and exists (
    select 1 from public.billing_access_grants g
     where g.workspace_id = p_workspace and g.financial_subject_id = p_subject
       and g.principal_user_id = auth.uid() and g.revoked_at is null);
$function$
