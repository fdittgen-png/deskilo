CREATE OR REPLACE FUNCTION public.till_terminal_fingerprint(p_secret_hash text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select upper(substr(p_secret_hash, 1, 4) || '-' || substr(p_secret_hash, 5, 4));
$function$
