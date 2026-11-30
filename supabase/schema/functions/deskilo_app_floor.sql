CREATE OR REPLACE FUNCTION public.deskilo_app_floor()
 RETURNS integer
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select null::int;
$function$
