-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.add_conversation_participant(p_conversation_id uuid, p_member_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_conversation public.conversations;
begin
  select * into v_conversation from public.conversations
   where id = p_conversation_id;
  if v_conversation.id is null
     or not public.is_conversation_admin(p_conversation_id) then
    raise exception 'only a group admin can add people';
  end if;
  perform public.require_feature(v_conversation.workspace_id, 'memberNotifications');
  if v_conversation.kind <> 'group' then
    raise exception 'a direct thread has exactly two people';
  end if;
  if not exists (
    select 1 from public.members
     where id = p_member_id
       and workspace_id = v_conversation.workspace_id
       and status = 'active'
  ) then
    raise exception 'no such member';
  end if;
  -- Re-adding someone who left clears their exit rather than making a
  -- second row: they get the group back, history included.
  insert into public.conversation_participants (conversation_id, member_id)
    values (p_conversation_id, p_member_id)
    on conflict (conversation_id, member_id)
      do update set left_at = null;
end;
$function$
