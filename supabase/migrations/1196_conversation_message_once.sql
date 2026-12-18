-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- #5153 -- a workspace conversation message is written once. A send repeated
-- after a lost answer carries the same request id: the server answers the
-- message it already wrote, never a second one. Two sends with the same words
-- and their own ids are two messages. Its refusals carry codes: DKN01 (no
-- such conversation, or not in it), DKN02 (no body or no request id), DKG07
-- (the request id already sent to another conversation).
-- send_conversation_message stays as it
-- is for the apps already released (ADR 0053); send_conversation_message_v2
-- is the same send with its request id.

alter table public.member_notes add column if not exists request_id uuid;
-- audience: all row readers -- an opaque id, nothing a reader of the message does not already see
comment on column public.member_notes.request_id is
  '#5153: the request id the sender wrote this message with; the same id from the same sender is one message.';
create unique index if not exists member_notes_sender_request_key
  on public.member_notes (from_member_id, request_id) where request_id is not null;

create or replace function public.send_conversation_message_v2(p_conversation_id uuid, p_body text, p_request_id uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_conversation public.conversations;
  v_me uuid;
  v_other uuid;
  v_id uuid;
  v_sent public.member_notes;
begin
  if p_request_id is null then raise exception 'request id required' using errcode = 'DKN02', detail = 'request_id'; end if;
  select * into v_conversation from public.conversations
   where id = p_conversation_id;
  if v_conversation.id is null then raise exception 'no such conversation' using errcode = 'DKN01', detail = 'conversation'; end if;
  if length(btrim(coalesce(p_body, ''))) = 0 then
    raise exception 'empty message' using errcode = 'DKN02', detail = 'body';
  end if;

  select p.member_id into v_me
    from public.conversation_participants p
    join public.members m on m.id = p.member_id
   where p.conversation_id = p_conversation_id
     and m.user_id = auth.uid()
     and m.status = 'active'
     and p.left_at is null;
  if v_me is null then raise exception 'not in this conversation' using errcode = 'DKN01', detail = 'conversation'; end if;

  -- The same request from the same sender, twice at once or once again later: one message, the same answer.
  perform pg_advisory_xact_lock(hashtextextended('conversation_message:' || v_me::text || p_request_id::text, 0));
  select * into v_sent from public.member_notes
   where from_member_id = v_me and request_id = p_request_id;
  if v_sent.id is not null then
    if v_sent.conversation_id is distinct from p_conversation_id then
      raise exception 'request id already used for another conversation' using errcode = 'DKG07';
    end if;
    return v_sent.id;
  end if;

  -- As send_conversation_message: a DIRECT message keeps its recipient, a GROUP message has none.
  if v_conversation.kind = 'direct' then
    select member_id into v_other from public.conversation_participants
     where conversation_id = p_conversation_id and member_id <> v_me
     limit 1;
  end if;

  insert into public.member_notes
    (workspace_id, from_member_id, to_member_id, body, conversation_id, request_id)
    values (v_conversation.workspace_id, v_me, v_other, btrim(p_body),
            p_conversation_id, p_request_id)
    returning id into v_id;
  return v_id;
end;
$fn$;
revoke execute on function public.send_conversation_message_v2(uuid, text, uuid) from public, anon;
grant execute on function public.send_conversation_message_v2(uuid, text, uuid) to authenticated;

select public.set_deskilo_schema_version(1196);
