-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.role_rights_i_may_give(p_workspace_id uuid)
 RETURNS text[]
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := (public.my_active_member(p_workspace_id)).id;
  v_held_back text[];
begin
  if not public.member_has_permission(v_me, 'manageRoles') then return '{}'; end if;
  v_held_back := public.rights_not_handed_on(v_me, public.role_permission_catalog());
  return array(select p from unnest(public.role_permission_catalog()) p where p <> all (v_held_back) order by p collate "C");
end
$function$
