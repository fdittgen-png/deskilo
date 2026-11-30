-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.update_managed_identity(p_member_id uuid, p_identity jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_identity jsonb;
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  select * into v_member from public.members where id = p_member_id;
  if not found then raise exception 'member not found'; end if;
  if v_member.user_id is not null then raise exception 'profile already claimed'; end if;
  if not public.can_manage_managed_profile(p_member_id) then
    raise exception 'not allowed to manage this profile' using errcode = 'DKN01';
  end if;
  v_identity := public.managed_identity_clean(p_identity);
  insert into public.managed_identities (member_id, workspace_id, identity)
  values (p_member_id, v_member.workspace_id, v_identity)
  on conflict (member_id) do update set identity = excluded.identity;
  update public.members
     set managed_name = public.managed_identity_name(v_identity),
         managed_identity = public.managed_identity_public(v_identity)
   where id = p_member_id;
  insert into public.data_access_log
    (workspace_id, actor_member_id, subject_member_id, category)
  select v_member.workspace_id, me.id, p_member_id, 'profile'
    from public.members me
   where me.workspace_id = v_member.workspace_id and me.user_id = auth.uid();
end;
$function$
