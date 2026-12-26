-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.create_group_conversation(p_workspace_id uuid, p_title text, p_member_ids uuid[])
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me public.members;
  v_id uuid;
  v_member uuid;
begin
  v_me := public.my_active_member(p_workspace_id);
  perform public.require_feature(p_workspace_id, 'memberNotifications');
  if length(btrim(coalesce(p_title, ''))) = 0 then
    raise exception 'a group needs a name';
  end if;

  begin
    insert into public.conversations (workspace_id, kind, title, created_by)
      values (p_workspace_id, 'group', btrim(p_title), v_me.id)
      returning id into v_id;
  exception when unique_violation then
    -- the client pins this substring
    raise exception 'a group with that name already exists';
  end;

  insert into public.conversation_participants
    (conversation_id, member_id, is_admin)
    values (v_id, v_me.id, true);

  foreach v_member in array coalesce(p_member_ids, '{}')
  loop
    if v_member <> v_me.id and exists (
      select 1 from public.members
       where id = v_member and workspace_id = p_workspace_id
         and status = 'active'
    ) then
      insert into public.conversation_participants (conversation_id, member_id)
        values (v_id, v_member)
        on conflict do nothing;
    end if;
  end loop;
  return v_id;
end;
$function$
