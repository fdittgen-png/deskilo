CREATE OR REPLACE FUNCTION public.account_display_name(p_user uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select nullif(p.display_name, '') from public.profiles p where p.id = p_user), '');
$function$
