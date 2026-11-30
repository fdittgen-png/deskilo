CREATE OR REPLACE FUNCTION public.level_booking_enabled(p_workspace_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.feature_effective(p_workspace_id, 'levelBooking');
$function$
