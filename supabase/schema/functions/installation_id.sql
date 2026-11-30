CREATE OR REPLACE FUNCTION public.installation_id()
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select installation_id from public.installation_identity;
$function$
