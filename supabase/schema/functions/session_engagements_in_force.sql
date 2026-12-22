-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_engagements_in_force(p_workspace_id uuid, p_practitioner_id uuid, p_service_id uuid, p_day date)
 RETURNS uuid[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with covering as (
    select e.id, e.kind from public.session_practitioner_engagements e
     where e.workspace_id = p_workspace_id and e.practitioner_id = p_practitioner_id
       and daterange(e.valid_from, e.valid_until, '[)') @> p_day
       and (not exists (select 1 from public.session_practitioner_engagement_services x where x.engagement_id = e.id)
            or exists (select 1 from public.session_practitioner_engagement_services x
                        where x.engagement_id = e.id and x.service_id = p_service_id)))
  select coalesce(
    (select array_agg(c.id order by c.id) from covering c where c.kind <> 'unstated'),
    (select array_agg(c.id order by c.id) from covering c where c.kind = 'unstated'),
    '{}'::uuid[])
$function$
