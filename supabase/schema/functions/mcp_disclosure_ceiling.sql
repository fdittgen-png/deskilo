CREATE OR REPLACE FUNCTION public.mcp_disclosure_ceiling()
 RETURNS text[]
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select coalesce((select optional_fields from public.mcp_disclosure_maximum where singleton), '{}'::text[]);
$function$
