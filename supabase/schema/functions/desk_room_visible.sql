CREATE OR REPLACE FUNCTION public.desk_room_visible(p_desk uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select public.room_visible(d.office_id) from public.desks d where d.id = p_desk), false);
$function$
