CREATE OR REPLACE FUNCTION public.public_page_service_limit()
 RETURNS integer
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$ select 12 $function$
