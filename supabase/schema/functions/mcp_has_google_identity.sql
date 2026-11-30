CREATE OR REPLACE FUNCTION public.mcp_has_google_identity()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  select auth.uid() is not null and exists (
    select 1 from auth.identities i
     where i.user_id = auth.uid() and i.provider = 'google');
$function$
