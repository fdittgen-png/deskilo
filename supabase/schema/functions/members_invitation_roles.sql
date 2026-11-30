-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.members_invitation_roles()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_inv public.invitations;
  v_giver uuid;
  v_key text;
  v_role public.workspace_roles;
begin
  if new.status <> 'active' or new.user_id is null then return null; end if;
  for v_inv in
    select * from public.invitations i
     where i.workspace_id = new.workspace_id
       and i.redeemed_by = new.user_id
       and i.roles_applied_at is null
       and cardinality(i.role_keys) > 0
     for update
  loop
    if v_inv.created_by is distinct from new.user_id then
      select m.id into v_giver from public.members m
       where m.workspace_id = new.workspace_id
         and m.user_id = v_inv.created_by;
      foreach v_key in array v_inv.role_keys loop
        select * into v_role from public.workspace_roles r
         where r.workspace_id = new.workspace_id and r.key = v_key;
        if v_role.id is null or not public.member_may_give_role(v_giver, v_role) then
          continue;
        end if;
        insert into public.workspace_role_members (workspace_id, role_id, member_id)
        values (new.workspace_id, v_role.id, new.id)
        on conflict (role_id, member_id) do nothing;
        if found then
          perform public.record_applied_event(
            new.workspace_id, 'role_change', v_giver, new.id,
            jsonb_build_object('role_key', v_role.key, 'role_id', v_role.id,
                               'role_names', v_role.names, 'assign', true,
                               'invitation', true));
        end if;
      end loop;
    end if;
    update public.invitations set roles_applied_at = now() where id = v_inv.id;
  end loop;
  return null;
end $function$
