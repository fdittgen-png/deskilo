-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.send_conversation_message(p_conversation_id uuid, p_body text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_conversation public.conversations;
  v_me uuid;
  v_other uuid;
  v_id uuid;
begin
  select * into v_conversation from public.conversations
   where id = p_conversation_id;
  if v_conversation.id is null then raise exception 'no such conversation'; end if;
  if length(btrim(coalesce(p_body, ''))) = 0 then
    raise exception 'empty message';
  end if;

  select p.member_id into v_me
    from public.conversation_participants p
    join public.members m on m.id = p.member_id
   where p.conversation_id = p_conversation_id
     and m.user_id = auth.uid()
     and m.status = 'active'
     and p.left_at is null;
  if v_me is null then raise exception 'not in this conversation'; end if;

  perform public.require_feature(v_conversation.workspace_id, 'memberNotifications');
  -- A DIRECT message keeps its `to_member_id`, so every path that has
  -- read it since 0089 — the push trigger, the read receipts, the
  -- recipient's RLS — keeps working unchanged. A GROUP message has no
  -- single recipient and leaves it null; group delivery reads the
  -- roster.
  if v_conversation.kind = 'direct' then
    select member_id into v_other from public.conversation_participants
     where conversation_id = p_conversation_id and member_id <> v_me
     limit 1;
  end if;

  insert into public.member_notes
    (workspace_id, from_member_id, to_member_id, body, conversation_id)
    values (v_conversation.workspace_id, v_me, v_other, btrim(p_body),
            p_conversation_id)
    returning id into v_id;
  return v_id;
end;
$function$
