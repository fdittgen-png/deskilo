CREATE OR REPLACE FUNCTION public.mcp_google_status()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  select jsonb_build_object(
    'google_linked', auth.uid() is not null and public.mcp_has_google_identity(),
    'google_session', public.mcp_google_session());
$function$
