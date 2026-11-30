-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.delete_account_group_message(p_message uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_group uuid;
begin
  perform public.mcp_require_native();
  select group_id into v_group from public.account_group_messages
   where id = p_message and author_id = auth.uid();
  if v_group is null or not public.account_group_member(v_group) then
    raise exception 'only the author can delete a message';
  end if;
  delete from public.account_group_messages where id = p_message;
  insert into public.message_events (message_kind, message_id, event, actor_user_id, detail)
  values ('group_message', p_message, 'deleted', auth.uid(),
          jsonb_build_object('context_kind', 'account_group', 'context_id', v_group));
end;
$function$
