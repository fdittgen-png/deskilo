CREATE OR REPLACE FUNCTION public.service_fulfilment_digest(p_text text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select encode(sha256(convert_to(coalesce(p_text, ''), 'UTF8')), 'hex');
$function$
