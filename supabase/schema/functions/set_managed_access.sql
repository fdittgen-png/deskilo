-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_managed_access(p_member_id uuid, p_access jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_member public.members;
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  select * into v_member from public.members where id = p_member_id;
  if not found then raise exception 'member not found'; end if;
  if v_member.user_id is not null then raise exception 'profile already claimed'; end if;
  if not (public.is_owner_of(v_member.workspace_id)
          or public.can_manage_managed_profile(p_member_id)) then
    raise exception 'not allowed to manage this profile' using errcode = 'DKN01';
  end if;
  if public.managed_access_names_somebody(p_access) then
    perform public.require_feature(v_member.workspace_id, 'managedProfileAccess');
  end if;
  update public.members set managed_access = coalesce(p_access, '{}'::jsonb)
   where id = p_member_id;
  insert into public.data_access_log
    (workspace_id, actor_member_id, subject_member_id, category)
  select v_member.workspace_id, me.id, p_member_id, 'profile'
    from public.members me
   where me.workspace_id = v_member.workspace_id and me.user_id = auth.uid();
end;
$function$
