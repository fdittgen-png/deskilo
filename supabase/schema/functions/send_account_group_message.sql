-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.send_account_group_message(p_group uuid, p_body text, p_expected_account uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
begin
  perform public.mcp_require_native();
  if auth.uid() is null or p_expected_account is distinct from auth.uid() then
    raise exception 'account changed';
  end if;
  if not public.account_group_member(p_group) then raise exception 'not in this group'; end if;
  if p_body is null or length(btrim(p_body)) not between 1 and 4000 then
    raise exception 'invalid message';
  end if;
  if (select count(*) from public.account_group_messages
       where author_id = auth.uid() and created_at > now() - interval '1 minute') >= 30 then
    raise exception 'message limit reached';
  end if;
  insert into public.account_group_messages (group_id, author_id, body)
  values (p_group, auth.uid(), btrim(p_body)) returning id into v_id;
  update public.account_groups set last_message_at = now() where id = p_group;
  return v_id;
end;
$function$
