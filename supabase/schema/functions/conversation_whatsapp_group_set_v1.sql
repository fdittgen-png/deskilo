-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.conversation_whatsapp_group_set_v1(p_conversation uuid, p_group_id uuid, p_seen uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_now jsonb;
begin
  perform public.mcp_require_native();
  -- two administrators at once: the second one sees what the first one chose
  perform 1 from public.conversations c where c.id = p_conversation for update;
  v_now := public.conversation_whatsapp_group_v1(p_conversation);
  if not (v_now ->> 'may_tie')::boolean
     or (p_group_id is not null and not (v_now -> 'choices') @> jsonb_build_array(jsonb_build_object('id', p_group_id))) then
    raise exception 'there is no such group for this conversation' using errcode = 'DKN01', detail = 'whatsapp_group_unknown';
  end if;
  if (v_now #>> '{tied,id}')::uuid is distinct from p_seen then
    raise exception 'the WhatsApp group of the conversation changed meanwhile' using errcode = 'DK409', detail = '{"reason": "changed_meanwhile"}';
  end if;
  if p_group_id is null then
    delete from public.conversation_whatsapp_groups t where t.conversation_id = p_conversation;
  else
    insert into public.conversation_whatsapp_groups (workspace_id, conversation_id, group_id)
    select c.workspace_id, c.id, p_group_id from public.conversations c where c.id = p_conversation
    on conflict (conversation_id) do update set group_id = excluded.group_id;
  end if;
end;
$function$
