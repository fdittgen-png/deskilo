-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.new_member_overage(p_workspace_id uuid, p_share integer)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when p_share = 0 and x.policy = 'payg' then 'blocked' else x.policy end
    from (select coalesce(w.billing_rules -> 'new_member_defaults' ->> 'overage_policy', 'blocked') as policy
            from public.workspaces w where w.id = p_workspace_id) x;
$function$
