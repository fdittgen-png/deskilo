CREATE OR REPLACE FUNCTION public.deskilo_schema_version()
 RETURNS integer
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select version from public.deskilo_schema_version where id;
$function$
