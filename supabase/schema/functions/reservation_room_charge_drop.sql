CREATE OR REPLACE FUNCTION public.reservation_room_charge_drop()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_open uuid;
begin
  select c.id into v_open from public.reservation_charges c
   where c.reservation_id = old.id and c.reversed_at is null;
  if v_open is not null then perform public.reservation_charge_reverse(v_open); end if;
  return old;
end;
$function$
