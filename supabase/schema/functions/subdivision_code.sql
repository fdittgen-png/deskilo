CREATE OR REPLACE FUNCTION public.subdivision_code(p text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select left(regexp_replace(upper(btrim(coalesce(p, ''))), '[^A-Z0-9-]', '', 'g'), 10)
$function$
