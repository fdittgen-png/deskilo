CREATE OR REPLACE FUNCTION public.till_layout_max_bytes()
 RETURNS integer
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$ select 262144 $function$
