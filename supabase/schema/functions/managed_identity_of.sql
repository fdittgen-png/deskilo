-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.managed_identity_of(p_member_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_me public.members;
  v_identity jsonb;
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  select * into v_member from public.members where id = p_member_id;
  if not found then raise exception 'member not found'; end if;
  if not public.can_manage_managed_profile(p_member_id) then
    raise exception 'not allowed to read this profile' using errcode = 'DKN01';
  end if;
  select identity into v_identity
    from public.managed_identities where member_id = p_member_id;
  select * into v_me from public.members
   where workspace_id = v_member.workspace_id and user_id = auth.uid();
  if v_me.id is not null and v_me.id <> p_member_id then
    insert into public.data_access_log
      (workspace_id, actor_member_id, subject_member_id, category)
    values (v_member.workspace_id, v_me.id, p_member_id, 'profile');
  end if;
  return coalesce(v_identity, '{}'::jsonb);
end;
$function$
