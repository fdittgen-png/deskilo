CREATE OR REPLACE FUNCTION public.system_column_names()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select array['created_datetime', 'modified_datetime', 'company_id', 'site_id',
               'created_by_user', 'modified_by_user'];
$function$
