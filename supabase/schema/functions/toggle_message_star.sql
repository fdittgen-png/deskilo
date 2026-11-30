-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.toggle_message_star(p_kind text, p_message_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  if p_kind not in ('member_note', 'account_message', 'inquiry_message', 'group_message') then
    raise exception 'unknown message kind';
  end if;
  if public.message_source(p_kind, p_message_id) is null then
    raise exception 'message unavailable';
  end if;
  if exists (select 1 from public.message_stars
              where message_kind = p_kind and message_id = p_message_id and user_id = auth.uid()) then
    delete from public.message_stars
     where message_kind = p_kind and message_id = p_message_id and user_id = auth.uid();
    return false;
  end if;
  insert into public.message_stars (message_kind, message_id, user_id)
  values (p_kind, p_message_id, auth.uid());
  return true;
end;
$function$
