CREATE OR REPLACE FUNCTION public.template_supported_schema_versions()
 RETURNS integer[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$ select array[1] $function$
