-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.delete_account_message(p_message uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_conversation uuid;
begin
  perform public.mcp_require_native();
  select conversation_id into v_conversation from public.account_messages
   where id = p_message and author_id = auth.uid();
  if v_conversation is null then raise exception 'only the author can delete a message'; end if;
  delete from public.account_messages where id = p_message;
  insert into public.message_events (message_kind, message_id, event, actor_user_id, detail)
  values ('account_message', p_message, 'deleted', auth.uid(),
          jsonb_build_object('context_kind', 'account_conversation',
                             'context_id', v_conversation));
end;
$function$
