CREATE OR REPLACE FUNCTION public.field_named_validators()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select array['email', 'phone', 'url']::text[];
$function$
