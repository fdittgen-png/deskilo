CREATE OR REPLACE FUNCTION public.capability_lock_key(p_workspace_id uuid, p_key text)
 RETURNS bigint
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select hashtextextended('capability:' || p_workspace_id::text || ':' || p_key, 0)
$function$
