CREATE OR REPLACE FUNCTION public.has_badge_pin()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.account_badge_pins where user_id = auth.uid());
$function$
