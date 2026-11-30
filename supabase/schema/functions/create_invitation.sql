-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.create_invitation(p_workspace_id uuid, p_is_admin boolean, p_first_name text DEFAULT ''::text, p_last_name text DEFAULT ''::text, p_member_id uuid DEFAULT NULL::uuid, p_also_prod boolean DEFAULT false)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_code text;
  v_member public.members;
  v_ws public.workspaces;
  v_role text;
  v_also boolean := coalesce(p_also_prod, false);
  v_first text := left(coalesce(p_first_name, ''), 120);
  v_last text := left(coalesce(p_last_name, ''), 120);
begin
  if p_is_admin then
    if not public.is_owner_of(p_workspace_id) then
      raise exception 'only owners may invite admins' using errcode = 'DKN01';
    end if;
  -- #2137 -- whoever manages the members invites one.
  elsif not (public.is_admin_of(p_workspace_id)
             or public.has_permission(p_workspace_id, 'manageMembers')) then
    raise exception 'only admins may invite members' using errcode = 'DKN01';
  end if;
  if p_member_id is not null then
    select * into v_member from public.members
     where id = p_member_id and workspace_id = p_workspace_id;
    if not found then raise exception 'member not found'; end if;
    if v_member.user_id is not null then raise exception 'profile already claimed'; end if;
    if p_is_admin then raise exception 'a handover grants membership, not admin'; end if;
    if not public.can_manage_managed_profile(p_member_id) then
      raise exception 'not allowed to manage this profile' using errcode = 'DKN01';
    end if;
    if v_first = '' then v_first := left(coalesce((select mi.identity->>'first_name' from public.managed_identities mi where mi.member_id = p_member_id), ''), 120); end if;
    if v_last = '' then v_last := left(coalesce((select mi.identity->>'last_name' from public.managed_identities mi where mi.member_id = p_member_id), ''), 120); end if;
    delete from public.invitations where member_id = p_member_id and redeemed_at is null;
  end if;

  if v_also then
    select * into v_ws from public.workspaces where id = p_workspace_id;
    if v_ws.pair_id is null or v_ws.environment <> 'dev' then
      raise exception 'this workspace has no production twin to join';
    end if;
    v_role := case when p_is_admin then 'admin' else 'member' end;
    if not public.role_holds(
         (select id from public.workspaces
           where pair_id = v_ws.pair_id and environment = 'prod'
             and id <> v_ws.id limit 1),
         v_role, 'accessProd') then
      raise exception
        'the % role has no access to the production workspace', v_role;
    end if;
  end if;

  insert into public.invitations
    (workspace_id, is_admin, invited_first_name, invited_last_name,
     created_by, member_id, also_prod, expires_at)
  values (p_workspace_id, p_is_admin, v_first, v_last, auth.uid(),
          p_member_id, v_also, now() + make_interval(days => least(
            (public.setting_value(p_workspace_id, 'security.invitation_expiry_days') #>> '{}')::int,
            (public.setting_value(null, 'security.invitation_expiry_days') #>> '{}')::int)))
  returning code into v_code;
  return v_code;
end;
$function$
