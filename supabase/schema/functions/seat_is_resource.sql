CREATE OR REPLACE FUNCTION public.seat_is_resource(p_seat_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select s.resource_kind <> 'seat' from public.seats s where s.id = p_seat_id), false);
$function$
