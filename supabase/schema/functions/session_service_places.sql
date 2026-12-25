-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_service_places(p_workspace_id uuid, p_service_id uuid, p_practitioner_id uuid, p_day date)
 RETURNS TABLE(engagement_id uuid, open_hours tstzmultirange, room_id uuid, room_name text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select w.engagement_id, w.open_hours, r.id, r.name
    from public.services s
         cross join lateral public.session_practitioner_ways(p_workspace_id, p_practitioner_id, s.id, p_day) w
         left join public.session_rooms r on r.workspace_id = s.workspace_id and r.retired_at is null
               and coalesce(s.delivery, 'on_site') <> 'online'
               and (s.room_kind is null or lower(btrim(r.kind)) = lower(btrim(s.room_kind)))
   where s.workspace_id = p_workspace_id and s.id = p_service_id and not isempty(w.open_hours)
     and (r.id is not null or s.delivery = 'online')
     and public.session_place_refusal(p_workspace_id, s.id, p_practitioner_id, r.id,
           case when w.engagement_id is not null then array[w.engagement_id] end) is null
$function$
