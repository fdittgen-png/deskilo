CREATE OR REPLACE FUNCTION public.badge_token_hash(p_token text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select encode(extensions.digest(p_token, 'sha256'), 'hex');
$function$
