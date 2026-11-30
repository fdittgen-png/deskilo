CREATE OR REPLACE FUNCTION public.mcp_is_delegated()
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb ? 'client_id';
$function$
