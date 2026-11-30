CREATE OR REPLACE FUNCTION public.is_this_installation(p_installation_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p_installation_id is not distinct from public.installation_id();
$function$
