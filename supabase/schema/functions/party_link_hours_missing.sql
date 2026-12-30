-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.party_link_hours_missing(l party_links)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when l.hours_shared_at is null or l.state <> 'confirmed' or exists (select 1 from public.party_link_engagements(l)) then null
              when public.dated_beside_real(l.workspace_id, l.target_workspace_id) then 'chosen_date'
              when exists (select 1 from public.session_practitioner_engagements e
                             join public.session_practitioner_engagement_suppliers es on es.engagement_id = e.id
                            where e.workspace_id = l.workspace_id and e.practitioner_id = l.practitioner_id) then 'supplier_link'
              else 'engagement' end
$function$
