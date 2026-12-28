-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mark_conversation_unread(p_conversation_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_me uuid; v_last timestamptz;
begin
  select p.member_id into v_me
    from public.conversation_participants p
    join public.members m on m.id = p.member_id
   where p.conversation_id = p_conversation_id
     and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null then return; end if;
  select max(n.created_at) into v_last from public.member_notes n
   where n.conversation_id = p_conversation_id and n.notice ->> 'kind' is distinct from 'whatsapp' and n.from_member_id <> v_me;
  if v_last is null then return; end if;
  update public.conversation_participants
     set last_read_at = v_last - interval '1 millisecond'
   where conversation_id = p_conversation_id and member_id = v_me;
end;
$function$
