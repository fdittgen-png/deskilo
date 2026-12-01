-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.public_profile_facets_catalogue()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
 select $json${"amenities":["wifi","meeting_room","kitchen","printer","parking","bike_parking"],"accessibility":["step_free_entrance","accessible_toilet","lift"]}$json$::jsonb
$function$
