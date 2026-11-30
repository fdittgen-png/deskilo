CREATE OR REPLACE FUNCTION public.is_admin_of(ws uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from public.members m
    where m.workspace_id = ws and m.user_id = auth.uid()
      and m.status = 'active' and (m.is_admin or m.is_owner)
  );
$function$
