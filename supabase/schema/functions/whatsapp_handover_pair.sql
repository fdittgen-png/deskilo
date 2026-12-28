-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_handover_pair(p_kind text, p_conversation uuid, OUT workspace_id uuid, OUT other_user uuid, OUT my_member uuid, OUT other_member uuid, OUT is_two boolean, OUT request_state text, OUT requested_by uuid)
 RETURNS record
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if p_kind = 'conversation' then
    select c.workspace_id, p.member_id, c.kind = 'direct', 'accepted'
      into workspace_id, my_member, is_two, request_state
      from public.conversations c
      join public.conversation_participants p on p.conversation_id = c.id and p.left_at is null
      join public.members m on m.id = p.member_id and m.user_id = auth.uid() and m.status = 'active'
     where c.id = p_conversation;
    if my_member is null then
      raise exception 'conversation unavailable' using errcode = 'DKN01', detail = 'conversation';
    end if;
    if is_two then
      select p.member_id, m.user_id into other_member, other_user
        from public.conversation_participants p
        join public.members m on m.id = p.member_id
       where p.conversation_id = p_conversation and p.member_id <> my_member
       limit 1;
    end if;
  elsif p_kind = 'account_conversation' then
    select case when c.user_a = auth.uid() then c.user_b else c.user_a end, true, c.request_state, c.requested_by
      into other_user, is_two, request_state, requested_by
      from public.account_conversations c
     where c.id = p_conversation and auth.uid() in (c.user_a, c.user_b);
    if is_two is null then
      raise exception 'conversation unavailable' using errcode = 'DKN01', detail = 'conversation';
    end if;
  else
    raise exception 'unknown context' using errcode = 'DKN02', detail = 'kind';
  end if;
end;
$function$
