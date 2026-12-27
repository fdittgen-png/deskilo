-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_ask_v1(p_kind text, p_conversation uuid, p_body text, p_request_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := auth.uid();
  v_pair record;
  v_message uuid;
begin
  select * into v_pair from public.whatsapp_handover_pair(p_kind, p_conversation);
  if p_request_id is null then
    raise exception 'request id required' using errcode = 'DKN02', detail = 'request_id';
  end if;
  if length(btrim(coalesce(p_body, ''))) = 0 then
    raise exception 'empty message' using errcode = 'DKN02', detail = 'body';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('whatsapp_ask:' || least(v_me, v_pair.other_user)::text
    || greatest(v_me, v_pair.other_user)::text, 0));
  select e.message_id into v_message from public.message_events e
   where e.actor_user_id = v_me and e.event = 'whatsapp_asked'
     and e.detail ->> 'request_id' = p_request_id::text and e.detail ->> 'context_id' = p_conversation::text;
  if v_message is not null then return v_message; end if;
  if public.whatsapp_handover_v1(p_kind, p_conversation) ->> 'state' <> 'theirs_missing' then
    raise exception 'whatsapp question not needed' using errcode = 'DKN03', detail = 'whatsapp_not_needed';
  end if;
  -- The record names the conversation and never the other person; who the two are is read from the conversation again.
  if exists (
    select 1 from public.message_events e
     where e.event = 'whatsapp_asked' and e.actor_user_id in (v_me, v_pair.other_user)
       and e.created_at > now() - make_interval(days => 7)
       and case e.detail ->> 'context_kind'
             when 'account_conversation' then exists (
               select 1 from public.account_conversations c
                where c.id = (e.detail ->> 'context_id')::uuid
                  and c.user_a = least(v_me, v_pair.other_user) and c.user_b = greatest(v_me, v_pair.other_user))
             else 2 = (
               select count(distinct p.member_id) from public.conversation_participants p
                 join public.members m on m.id = p.member_id
                where p.conversation_id = (e.detail ->> 'context_id')::uuid
                  and (m.user_id in (v_me, v_pair.other_user) or m.id = v_pair.other_member)) end) then
    raise exception 'whatsapp already asked' using errcode = 'DKN03', detail = 'whatsapp_already_asked';
  end if;
  if v_pair.request_state <> 'accepted' and v_pair.requested_by = v_me then
    raise exception 'request pending' using errcode = 'DKN03', detail = 'request_pending';
  end if;
  if p_kind = 'conversation' then
    v_message := public.send_conversation_message_v2(p_conversation, p_body, p_request_id);
  else
    v_message := (public.account_message_send_core(v_me, v_pair.other_user, p_body, p_request_id) ->> 'message_id')::uuid;
  end if;
  insert into public.message_events (message_kind, message_id, event, actor_user_id, detail)
  values (case p_kind when 'conversation' then 'member_note' else 'account_message' end, v_message, 'whatsapp_asked', v_me,
          jsonb_build_object('context_kind', p_kind, 'context_id', p_conversation, 'request_id', p_request_id));
  return v_message;
end;
$function$
