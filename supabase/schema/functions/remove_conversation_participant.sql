-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remove_conversation_participant(p_conversation_id uuid, p_member_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_me public.members;
begin
  if not public.is_conversation_admin(p_conversation_id) then
    raise exception 'only a group admin can remove people';
  end if;
  select m.* into v_me from public.members m
    join public.conversation_participants p on p.member_id = m.id
   where p.conversation_id = p_conversation_id and m.user_id = auth.uid();
  -- An admin removing themselves is a LEAVE, and leave() has the
  -- last-admin rule. Routing it here would let the last admin strand the
  -- group with nobody able to manage it.
  if v_me.id = p_member_id then
    raise exception 'use leave_conversation to remove yourself';
  end if;
  update public.conversation_participants
     set left_at = now()
   where conversation_id = p_conversation_id
     and member_id = p_member_id
     and left_at is null;
end;
$function$
