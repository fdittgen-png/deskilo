CREATE OR REPLACE FUNCTION public.setup_level_arguments()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select array['workspace_id', 'request_id', 'preset']
         || array(select p->>'process' from jsonb_array_elements(public.setup_level_catalogue()->'processes') p);
$function$
