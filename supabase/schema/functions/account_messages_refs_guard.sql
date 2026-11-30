-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.account_messages_refs_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_users uuid[];
begin
  if new.body is null or position('[' in new.body) = 0 then return new; end if;
  select array[c.user_a, c.user_b] into v_users
    from public.account_conversations c where c.id = new.conversation_id;
  if not public.message_refs_allowed(new.body, v_users) then
    raise exception 'references are only shared with members of the same workspace';
  end if;
  return new;
end;
$function$
