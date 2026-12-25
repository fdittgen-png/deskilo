-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_place_refusal(p_workspace_id uuid, p_service_id uuid, p_practitioner_id uuid, p_room_id uuid DEFAULT NULL::uuid, p_engagements uuid[] DEFAULT NULL::uuid[])
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
    when exists (select 1 from public.service_category_practitioners x where x.category_id = s.category_id)
     and not exists (select 1 from public.service_category_practitioners x
                      where x.category_id = s.category_id and x.practitioner_id = p_practitioner_id) then 'practitioner_activity'
    when p_room_id is null then null
    when exists (select 1 from public.service_category_rooms x where x.category_id = s.category_id)
     and not exists (select 1 from public.service_category_rooms x
                      where x.category_id = s.category_id and x.room_id = p_room_id) then 'room_activity'
    when cardinality(p_engagements) > 0
     and not exists (select 1 from unnest(p_engagements) e
                      where not exists (select 1 from public.session_practitioner_engagement_rooms x where x.engagement_id = e)
                         or exists (select 1 from public.session_practitioner_engagement_rooms x
                                     where x.engagement_id = e and x.room_id = p_room_id)) then 'room_engagement'
  end
    from public.services s where s.workspace_id = p_workspace_id and s.id = p_service_id
$function$
