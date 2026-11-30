CREATE OR REPLACE FUNCTION public.public_profile_facets_catalogue()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
 select $json${"amenities":["wifi","meeting_room","kitchen","printer","parking","bike_parking"],"accessibility":["step_free_entrance","accessible_toilet","lift"]}$json$::jsonb
$function$
