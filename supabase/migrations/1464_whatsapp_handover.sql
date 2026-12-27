-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (an app of the last release calls none of the new functions; the new line of a conversation it shows as the plain sentence
-- "Went on in WhatsApp", because it does not know the kind of the notice)
--
-- Two people go on in WhatsApp from their conversation in DesKilo.
--
--   * whatsapp_handover_v1 says whether the two can, and gives the number of the other one only where "Who sees what" shows it
--     to the caller. No number, a hidden one and a blocked person are one answer.
--   * whatsapp_handover_note_v1 leaves one line in the conversation: who went on, and when. It rings nobody.
--   * whatsapp_ask_v1 asks the other one for a number with one ordinary message, once a week for the two.
-- Nothing is sent to WhatsApp by the server, and no table keeps a number or a text of it.

-- The record that somebody asked, beside the other things that happen to a message. It is in the export of one's own data and
-- loses its person with the account, like every row of this table.
alter table public.message_events drop constraint message_events_event_check;
alter table public.message_events add constraint message_events_event_check
  check (event in ('sent', 'read', 'forwarded', 'deleted', 'captured', 'whatsapp_asked'));

-- Who the caller and the other one of a conversation are. Refuses everybody who may not read the conversation, assistants with
-- them, with the same words for one that does not exist. Not for callers: it names the account of the other one.
create or replace function public.whatsapp_handover_pair(p_kind text, p_conversation uuid,
  out workspace_id uuid, out other_user uuid, out my_member uuid, out other_member uuid, out is_two boolean,
  out request_state text, out requested_by uuid)
language plpgsql stable security definer set search_path = public as $fn$
begin
  perform public.mcp_require_native();
  if p_kind = 'conversation' then
    select c.workspace_id, p.member_id, c.kind = 'direct', 'accepted'
      into workspace_id, my_member, is_two, request_state
      from public.conversations c
      join public.conversation_participants p on p.conversation_id = c.id and p.left_at is null
      join public.members m on m.id = p.member_id and m.user_id = auth.uid() and m.status = 'active'
     where c.id = p_conversation;
    if my_member is null then
      raise exception 'conversation unavailable' using errcode = 'DKN01', detail = 'conversation';
    end if;
    if is_two then
      select p.member_id, m.user_id into other_member, other_user
        from public.conversation_participants p
        join public.members m on m.id = p.member_id
       where p.conversation_id = p_conversation and p.member_id <> my_member
       limit 1;
    end if;
  elsif p_kind = 'account_conversation' then
    select case when c.user_a = auth.uid() then c.user_b else c.user_a end, true, c.request_state, c.requested_by
      into other_user, is_two, request_state, requested_by
      from public.account_conversations c
     where c.id = p_conversation and auth.uid() in (c.user_a, c.user_b);
    if is_two is null then
      raise exception 'conversation unavailable' using errcode = 'DKN01', detail = 'conversation';
    end if;
  else
    raise exception 'unknown context' using errcode = 'DKN02', detail = 'kind';
  end if;
end;
$fn$;
revoke execute on function public.whatsapp_handover_pair(text, uuid) from public, anon, authenticated;

-- Whether the caller can go on in WhatsApp with the other one of a conversation, and with which number: state is ready,
-- mine_missing, theirs_missing, off or not_two, and number is empty for every state but ready.
create or replace function public.whatsapp_handover_v1(p_kind text, p_conversation uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_pair record;
  v_mine text;
  v_theirs text;
  v_state text;
begin
  select * into v_pair from public.whatsapp_handover_pair(p_kind, p_conversation);
  select btrim(coalesce(p.whatsapp, '')) into v_mine from public.profiles p where p.id = auth.uid();
  -- One question for all: the choice of the owner, which a block answers with no. A missing number, a hidden one and a blocked
  -- person leave the same empty text here, and nothing after this line can tell them apart.
  v_theirs := coalesce((select btrim(p.whatsapp) from public.profiles p
                         where p.id = v_pair.other_user
                           and public.community_field_shown(p.id, 'contact_channels', auth.uid())), '');
  v_state := case
    when not v_pair.is_two then 'not_two'
    when v_pair.workspace_id is not null
         and not public.feature_effective(v_pair.workspace_id, 'whatsappIntegration') then 'off'
    when coalesce(v_mine, '') = '' then 'mine_missing'
    when v_theirs = '' then 'theirs_missing'
    else 'ready' end;
  return jsonb_build_object('state', v_state, 'number', case when v_state = 'ready' then v_theirs else '' end);
end;
$fn$;
revoke execute on function public.whatsapp_handover_v1(text, uuid) from public, anon;
grant execute on function public.whatsapp_handover_v1(text, uuid) to authenticated;

-- Leaves the line "went on in WhatsApp" in a conversation; false when the caller has one there from the last ten minutes, or
-- when the conversation is still a request, which a line of the app must neither answer nor use up.
create or replace function public.whatsapp_handover_note_v1(p_kind text, p_conversation uuid)
returns boolean language plpgsql security definer set search_path = public as $fn$
declare
  v_pair record;
  v_since timestamptz := now() - make_interval(mins => 10);
  v_seen boolean := false;
  v_note uuid;
begin
  select * into v_pair from public.whatsapp_handover_pair(p_kind, p_conversation);
  if public.whatsapp_handover_v1(p_kind, p_conversation) ->> 'state' <> 'ready' then
    raise exception 'whatsapp unavailable' using errcode = 'DKN03', detail = 'whatsapp_unavailable';
  end if;
  if v_pair.request_state <> 'accepted' then return false; end if;
  -- Two taps at once are one line.
  perform pg_advisory_xact_lock(hashtextextended('whatsapp_note:' || p_conversation::text || auth.uid()::text, 0));
  if p_kind = 'conversation' then
    if exists (select 1 from public.member_notes n
                where n.conversation_id = p_conversation and n.from_member_id = v_pair.my_member
                  and n.notice ->> 'kind' = 'whatsapp' and n.created_at > v_since) then
      return false;
    end if;
    -- Whether the other one had read everything: then the line leaves it so.
    select not exists (select 1 from public.member_notes n
                        where n.conversation_id = p_conversation and n.from_member_id <> p.member_id
                          and n.created_at > coalesce(p.last_read_at, '-infinity')) into v_seen
      from public.conversation_participants p
     where p.conversation_id = p_conversation and p.member_id = v_pair.other_member;
  elsif exists (select 1 from public.account_messages m
                 where m.conversation_id = p_conversation and m.author_id = auth.uid()
                   and m.notice ->> 'kind' = 'whatsapp' and m.created_at > v_since) then
    return false;
  end if;
  v_note := public.post_context_notice(p_kind, p_conversation,
    jsonb_build_object('kind', 'whatsapp', 'actor_name', public.account_display_name(auth.uid()), 'at', now()),
    'Went on in WhatsApp');
  if p_kind = 'account_conversation' then
    update public.account_messages set read_at = now() where id = v_note;
  elsif v_seen then
    update public.conversation_participants set last_read_at = now()
     where conversation_id = p_conversation and member_id = v_pair.other_member;
  end if;
  return true;
end;
$fn$;
revoke execute on function public.whatsapp_handover_note_v1(text, uuid) from public, anon;
grant execute on function public.whatsapp_handover_note_v1(text, uuid) to authenticated;

-- Whether one of two people asked the other one for a number in the last seven days, in whichever conversation. The record
-- names the conversation and never the other person; who the two are is read from the conversation again. Not for callers.
create or replace function public.whatsapp_asked_lately(p_me uuid, p_other uuid, p_other_member uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (
    select 1 from public.message_events e
     where e.event = 'whatsapp_asked' and e.actor_user_id in (p_me, p_other)
       and e.created_at > now() - make_interval(days => 7)
       and case e.detail ->> 'context_kind'
             when 'account_conversation' then exists (
               select 1 from public.account_conversations c
                where c.id = (e.detail ->> 'context_id')::uuid
                  and c.user_a = least(p_me, p_other) and c.user_b = greatest(p_me, p_other))
             else 2 = (
               select count(distinct p.member_id) from public.conversation_participants p
                 join public.members m on m.id = p.member_id
                where p.conversation_id = (e.detail ->> 'context_id')::uuid
                  and (m.user_id in (p_me, p_other) or m.id = p_other_member)) end);
$fn$;
revoke execute on function public.whatsapp_asked_lately(uuid, uuid, uuid) from public, anon, authenticated;

-- Asks the other one for a number with one ordinary message, whose words the app writes in the language of the person who asks.
-- One question a week for the two, whoever asks and in whichever conversation. The same request again is the same message.
create or replace function public.whatsapp_ask_v1(p_kind text, p_conversation uuid, p_body text, p_request_id uuid)
returns uuid language plpgsql security definer set search_path = public as $fn$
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
  if public.whatsapp_asked_lately(v_me, v_pair.other_user, v_pair.other_member) then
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
$fn$;
revoke execute on function public.whatsapp_ask_v1(text, uuid, text, uuid) from public, anon;
grant execute on function public.whatsapp_ask_v1(text, uuid, text, uuid) to authenticated;

-- The push of a message in a conversation of a business. The line "went on in WhatsApp" has none: the telephone of the other
-- one rings when the message in WhatsApp arrives.
create or replace function public.notify_member_note()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_cfg public.push_config;
begin
  if new.notice ->> 'kind' = 'whatsapp' then return new; end if;
  select * into v_cfg from public.push_config where id;
  if v_cfg.functions_url is not null then
    begin
      perform net.http_post(
        url := v_cfg.functions_url || '/send-push',
        headers := public.push_delivery_headers(v_cfg.anon_key),
        body := jsonb_build_object('note_id', new.id),
        timeout_milliseconds := 5000
      );
    exception when others then
      null;  -- best-effort: push must never fail the note
    end;
  end if;
  return new;
end;
$fn$;

select public.set_deskilo_schema_version(1464);
