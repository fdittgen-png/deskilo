-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.react_to_message(p_kind text, p_message_id uuid, p_emoji text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_current text;
begin
  perform public.mcp_require_native();
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  if p_kind not in ('member_note', 'account_message', 'inquiry_message', 'group_message') then
    raise exception 'unknown message kind';
  end if;
  if public.message_source(p_kind, p_message_id) is null then
    raise exception 'message unavailable';
  end if;
  if (select count(*) from public.message_reactions
       where user_id = auth.uid() and created_at > now() - interval '1 minute') >= 60 then
    raise exception 'message limit reached';
  end if;
  select emoji into v_current from public.message_reactions
   where message_kind = p_kind and message_id = p_message_id and user_id = auth.uid();
  if p_emoji is null or btrim(p_emoji) = '' or v_current = p_emoji then
    delete from public.message_reactions
     where message_kind = p_kind and message_id = p_message_id and user_id = auth.uid();
    return;
  end if;
  insert into public.message_reactions (message_kind, message_id, user_id, emoji)
  values (p_kind, p_message_id, auth.uid(), p_emoji)
  on conflict (message_kind, message_id, user_id) do update
    set emoji = excluded.emoji, created_at = now();
end;
$function$
