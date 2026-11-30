-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.personal_directory_relationships(p_user uuid)
 RETURNS TABLE(network_id text, permitted_name text, fresh boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select w.network_id, w.name, true
    from public.members m
    join public.workspaces w on w.id = m.workspace_id
   where m.user_id = p_user and m.status = 'active'
     and public.feature_effective(w.id, 'membersDirectory')
  union
  select f.network_id,
         case when exists (select 1 from public.enrolled_installations e
                            where e.installation_id = f.source_installation_id
                              and e.enabled and e.enrolled_at = f.enrolment_epoch)
              then f.workspace_name end,
         public.membership_fact_in_force(p_user, f.network_id, array['active'])
    from public.membership_facts f
   where f.user_id = p_user and f.status = 'active' and f.members_directory
     and not exists (select 1 from public.workspaces w where w.network_id = f.network_id);
$function$
