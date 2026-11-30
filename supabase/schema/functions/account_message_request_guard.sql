-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.account_message_request_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_c public.account_conversations;
begin
  select * into v_c from public.account_conversations where id = new.conversation_id;
  if public.account_blocked_between(v_c.user_a, v_c.user_b) then
    raise exception 'recipient unavailable';
  end if;
  if v_c.id is null or v_c.request_state = 'accepted' then return new; end if;
  if new.author_id is distinct from v_c.requested_by then
    -- the person asked answers: that accepts the request.
    update public.account_conversations set request_state = 'accepted'
     where id = v_c.id;
    return new;
  end if;
  if exists (select 1 from public.account_messages m
              where m.conversation_id = v_c.id and m.author_id = new.author_id) then
    raise exception 'request pending';
  end if;
  return new;
end;
$function$
