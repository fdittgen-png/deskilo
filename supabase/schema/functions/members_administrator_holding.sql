-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.members_administrator_holding()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_role uuid;
  v_holds boolean := new.is_admin and not new.is_owner
                     and new.co_owner <> 'active';
begin
  if tg_op = 'INSERT' and not v_holds then return null; end if;
  if tg_op = 'UPDATE'
     and (old.is_admin and not old.is_owner and old.co_owner <> 'active')
         is not distinct from v_holds then
    return null;
  end if;
  v_role := public.ensure_administrator_role(new.workspace_id);
  if v_holds then
    insert into public.workspace_role_members (workspace_id, role_id, member_id)
    values (new.workspace_id, v_role, new.id)
    on conflict (role_id, member_id) do nothing;
  else
    delete from public.workspace_role_members
     where role_id = v_role and member_id = new.id;
  end if;
  return null;
end $function$
