-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mark_conversation_read(p_conversation_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_me uuid;
begin
  select p.member_id into v_me
    from public.conversation_participants p
    join public.members m on m.id = p.member_id
   where p.conversation_id = p_conversation_id
     and m.user_id = auth.uid()
     and m.status = 'active';
  if v_me is null then return; end if;

  update public.conversation_participants
     set last_read_at = now()
   where conversation_id = p_conversation_id and member_id = v_me;

  -- Only messages addressed TO me, and only once: re-opening a thread
  -- must not move a receipt that already exists, or the sender sees the
  -- read time drift every time the reader glances at it.
  update public.member_notes
     set read_at = now()
   where conversation_id = p_conversation_id
     and to_member_id = v_me
     and read_at is null;
end;
$function$
