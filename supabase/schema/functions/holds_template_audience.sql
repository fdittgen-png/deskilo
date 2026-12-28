-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.holds_template_audience(p_template_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from public.workspace_template_audiences a
      join public.workspace_templates t on t.id = a.template_id
      join public.workspaces o on o.id = t.owner_workspace_id
     where a.template_id = p_template_id
       and case when a.target_workspace_id is not null
             then public.has_permission(a.target_workspace_id, 'manageConfiguration')
                  and a.target_workspace_id in (select public.template_linked_businesses(o.id))
             else o.organisation_id = a.organisation_id
                  and exists (select 1 from public.workspaces w
                               where w.organisation_id = a.organisation_id
                                 and not (w.pair_id is not null and w.environment <> 'prod')
                                 and public.has_permission(w.id, 'manageConfiguration')) end);
$function$
