CREATE OR REPLACE FUNCTION public.mcp_confirmation_expires_at()
 RETURNS timestamp with time zone
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select now() + make_interval(mins => (public.setting_value(null, 'mcp.confirmation_expiry_minutes') #>> '{}')::int)
$function$
