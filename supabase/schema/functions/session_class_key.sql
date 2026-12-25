-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_class_key(p_by text, p_service_id uuid, p_room_id uuid, p_local_start timestamp without time zone)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case p_by when 'service' then p_service_id::text
                   when 'room' then coalesce(p_room_id::text, 'none')
                   when 'weekday' then extract(isodow from p_local_start)::int::text
                   when 'hour' then extract(hour from p_local_start)::int::text end
$function$
