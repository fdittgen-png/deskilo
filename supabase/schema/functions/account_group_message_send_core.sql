-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.account_group_message_send_core(p_me uuid, p_group uuid, p_body text, p_request uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_sent public.account_group_messages;
begin
  if p_request is null then
    raise exception 'request id required' using errcode = 'DKN02', detail = 'request_id';
  end if;
  if p_body is null or length(btrim(p_body)) not between 1 and 4000 then
    raise exception 'invalid message' using errcode = 'DKN02', detail = 'body';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('account_group_message:' || p_me::text, 0));
  if not public.account_group_member_is(p_group, p_me) then
    raise exception 'not in this group' using errcode = 'DKN01', detail = 'conversation';
  end if;
  select * into v_sent from public.account_group_messages m where m.author_id = p_me and m.request_id = p_request;
  if v_sent.id is not null then
    if v_sent.group_id <> p_group then
      raise exception 'request id already used for another conversation' using errcode = 'DKG07';
    end if;
    if v_sent.edited_at is null and v_sent.body is distinct from btrim(p_body) then
      raise exception 'request id already used for another text' using errcode = 'DKG07';
    end if;
    return jsonb_build_object('conversation_id', p_group, 'message_id', v_sent.id);
  end if;
  if (select count(*) from public.account_group_messages where author_id = p_me and created_at > now() - make_interval(mins => 1)) >= 30 then
    raise exception 'message limit reached' using errcode = 'DKN03', detail = 'message_limit';
  end if;
  insert into public.account_group_messages (group_id, author_id, body, request_id)
  values (p_group, p_me, btrim(p_body), p_request) returning * into v_sent;
  update public.account_groups set last_message_at = now() where id = p_group;
  return jsonb_build_object('conversation_id', p_group, 'message_id', v_sent.id);
end;
$function$
