-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_may_give_role(p_giver uuid, p_role workspace_roles)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_giver public.members;
begin
  select * into v_giver from public.members where id = p_giver;
  if v_giver.id is null or v_giver.status <> 'active'
     or v_giver.workspace_id <> p_role.workspace_id then
    return false;
  end if;
  if p_role.builtin or not p_role.active then return false; end if;
  if not public.feature_effective(p_role.workspace_id, 'customRoles') then
    return false;
  end if;
  if not public.member_has_permission(p_giver, 'manageRoles') then
    return false;
  end if;
  return cardinality(public.rights_not_handed_on(p_giver, p_role.permissions)) = 0;
end
$function$
