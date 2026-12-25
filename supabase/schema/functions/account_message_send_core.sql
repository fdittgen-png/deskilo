-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.account_message_send_core(p_me uuid, p_recipient uuid, p_body text, p_request uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_a uuid := least(p_me, p_recipient);
  v_b uuid := greatest(p_me, p_recipient);
  v_sent public.account_messages;
  v_id uuid;
  v_state text := 'accepted';
begin
  if p_request is null then
    raise exception 'request id required' using errcode = 'DKN02', detail = 'request_id';
  end if;
  if p_recipient is null or p_recipient = p_me or p_body is null or length(btrim(p_body)) not between 1 and 4000 then
    raise exception 'invalid message' using errcode = 'DKN02', detail = 'body';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(v_a::text || v_b::text, 1791));
  -- the same send again: its answer was lost, the message stands
  select * into v_sent from public.account_messages m where m.author_id = p_me and m.request_id = p_request;
  if v_sent.id is not null then
    if not exists (select 1 from public.account_conversations c where c.id = v_sent.conversation_id and c.user_a = v_a and c.user_b = v_b) then
      raise exception 'request id already used for another conversation' using errcode = 'DKG07';
    end if;
    if v_sent.edited_at is null and v_sent.body is distinct from btrim(p_body) then
      raise exception 'request id already used for another text' using errcode = 'DKG07';
    end if;
    return jsonb_build_object('conversation_id', v_sent.conversation_id, 'message_id', v_sent.id);
  end if;
  if public.account_blocked_between(p_me, p_recipient) then
    raise exception 'recipient unavailable' using errcode = 'DKN03', detail = 'recipient_unavailable';
  end if;
  select id into v_id from public.account_conversations where user_a = v_a and user_b = v_b;
  if v_id is null then
    if not public.account_field_visible_to(p_recipient, 'reachability', p_me) then
      if public.account_audience_of(p_recipient, 'reachability') = 'nobody' then
        raise exception 'recipient unavailable' using errcode = 'DKN03', detail = 'recipient_unavailable';
      end if;
      if (select count(*) from public.account_conversations c
           where c.requested_by = p_me and c.request_state <> 'accepted' and c.created_datetime > now() - make_interval(days => 1))
         >= (public.setting_value(null, 'messaging.message_requests_per_day') #>> '{}')::int then
        raise exception 'message limit reached' using errcode = 'DKN03', detail = 'message_limit';
      end if;
      v_state := 'pending';
    end if;
    insert into public.account_conversations (user_a, user_b, request_state, requested_by)
    values (v_a, v_b, v_state, case when v_state = 'pending' then p_me end) returning id into v_id;
  end if;
  if (select count(*) from public.account_messages where author_id = p_me and created_at > now() - make_interval(mins => 1)) >= 30 then
    raise exception 'message limit reached' using errcode = 'DKN03', detail = 'message_limit';
  end if;
  insert into public.account_messages (conversation_id, author_id, body, request_id)
  values (v_id, p_me, btrim(p_body), p_request) returning * into v_sent;
  update public.account_conversations set updated_at = now() where id = v_id;
  return jsonb_build_object('conversation_id', v_id, 'message_id', v_sent.id);
end;
$function$
