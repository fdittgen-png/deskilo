-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_message_forward_lock(p_kind text, p_message_id uuid, p_locked boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_src jsonb;
begin
  perform public.mcp_require_native();
  v_src := public.message_source(p_kind, p_message_id);
  if v_src is null or p_locked is null
     or v_src->>'author_user_id' is distinct from auth.uid()::text then
    raise exception 'only the author can lock a message';
  end if;
  if p_kind = 'member_note' then
    update public.member_notes set no_forward = p_locked where id = p_message_id;
  elsif p_kind = 'account_message' then
    update public.account_messages set no_forward = p_locked where id = p_message_id;
  elsif p_kind = 'group_message' then
    update public.account_group_messages set no_forward = p_locked where id = p_message_id;
  else
    update public.space_inquiry_messages set no_forward = p_locked where id = p_message_id;
  end if;
end;
$function$
