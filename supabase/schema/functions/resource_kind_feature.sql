CREATE OR REPLACE FUNCTION public.resource_kind_feature(p_kind text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case p_kind when 'room' then 'meetingRooms' when 'parking' then 'parking' end;
$function$
