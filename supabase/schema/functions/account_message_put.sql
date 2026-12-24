-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.account_message_put(p_recipient uuid, p_body text, p_expected_account uuid, p_known boolean)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_id uuid; v_a uuid; v_b uuid; v_state text := 'accepted';
begin
  if auth.uid() is null or p_expected_account is distinct from auth.uid() then raise exception 'account changed'; end if;
  if p_recipient is null or p_recipient = auth.uid() or p_body is null
     or length(btrim(p_body)) not between 1 and 4000 then raise exception 'invalid message'; end if;
  if public.account_blocked_between(auth.uid(), p_recipient) then
    raise exception 'recipient unavailable';
  end if;
  v_a := least(auth.uid(), p_recipient); v_b := greatest(auth.uid(), p_recipient);
  perform pg_advisory_xact_lock(hashtextextended(v_a::text || v_b::text, 1791));
  select id into v_id from public.account_conversations where user_a = v_a and user_b = v_b;
  if v_id is null then
    if not public.account_field_visible_to(p_recipient, 'reachability', auth.uid()) then
      -- outside my reachability is a REQUEST, unless I said "only me".
      if public.account_audience_of(p_recipient, 'reachability') = 'nobody' then
        raise exception 'recipient unavailable';
      end if;
      if not p_known then
        if (select count(*) from public.account_conversations c
             where c.requested_by = auth.uid() and c.request_state <> 'accepted'
               and c.created_datetime > now() - interval '1 day') >= (public.setting_value(null, 'messaging.message_requests_per_day') #>> '{}')::int then
          raise exception 'message limit reached';
        end if;
        v_state := 'pending';
      end if;
    end if;
    insert into public.account_conversations (user_a, user_b, request_state, requested_by)
    values (v_a, v_b, v_state, case when v_state = 'pending' then auth.uid() end)
    returning id into v_id;
  end if;
  if (select count(*) from public.account_messages
       where author_id = auth.uid() and created_at > now() - interval '1 minute') >= 30 then
    raise exception 'message limit reached';
  end if;
  insert into public.account_messages (conversation_id, author_id, body) values (v_id, auth.uid(), btrim(p_body));
  update public.account_conversations set updated_at = now() where id = v_id;
  return v_id;
end;
$function$
