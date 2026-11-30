CREATE OR REPLACE FUNCTION public.reservation_uses_seat_quota(r reservations)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select s.resource_kind = 'seat' from public.seats s where s.id = r.seat_id), true);
$function$
