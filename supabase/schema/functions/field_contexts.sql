CREATE OR REPLACE FUNCTION public.field_contexts()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select array['profile', 'managed_member', 'join_request']::text[];
$function$
