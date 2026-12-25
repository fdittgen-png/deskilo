-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_engagement_takes_room(p_engagement_id uuid, p_room_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select not exists (select 1 from public.session_practitioner_engagement_rooms x where x.engagement_id = p_engagement_id)
      or exists (select 1 from public.session_practitioner_engagement_rooms x
                  where x.engagement_id = p_engagement_id and x.room_id = p_room_id)
$function$
