CREATE OR REPLACE FUNCTION public.mcp_redirect_host(p_uri text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select nullif(lower(regexp_replace(substring(p_uri from '^[A-Za-z][A-Za-z0-9+.-]*://([^/?#]*)'),
                                     '^.*@', '')), '');
$function$
