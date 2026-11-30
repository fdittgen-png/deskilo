CREATE OR REPLACE FUNCTION public.bi_report_dimensions()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select array['level', 'resource']::text[];
$function$
