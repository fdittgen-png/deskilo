-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.post_context_notice(p_context_kind text, p_context_id uuid, p_notice jsonb, p_body text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
  v_conv public.conversations;
  v_me uuid;
  v_other uuid;
begin
  if p_context_kind = 'conversation' then
    select * into v_conv from public.conversations where id = p_context_id;
    select p.member_id into v_me
      from public.conversation_participants p
      join public.members m on m.id = p.member_id
     where p.conversation_id = p_context_id
       and m.user_id = auth.uid() and m.status = 'active';
    if v_conv.id is null or v_me is null then return null; end if;
    if v_conv.kind = 'direct' then
      select member_id into v_other from public.conversation_participants
       where conversation_id = p_context_id and member_id <> v_me limit 1;
    end if;
    insert into public.member_notes
      (workspace_id, from_member_id, to_member_id, body, conversation_id, notice)
    values (v_conv.workspace_id, v_me, v_other, p_body, p_context_id, p_notice)
    returning id into v_id;
  elsif p_context_kind = 'account_conversation' then
    if not exists (select 1 from public.account_conversations c
                    where c.id = p_context_id and auth.uid() in (c.user_a, c.user_b)) then
      return null;
    end if;
    insert into public.account_messages (conversation_id, author_id, body, notice)
    values (p_context_id, auth.uid(), p_body, p_notice)
    returning id into v_id;
    update public.account_conversations set updated_at = now() where id = p_context_id;
  elsif p_context_kind = 'inquiry' then
    if public.inquiry_role(p_context_id) is null then return null; end if;
    insert into public.space_inquiry_messages (inquiry_id, author_user_id, body, notice)
    values (p_context_id, auth.uid(), p_body, p_notice)
    returning id into v_id;
    update public.space_inquiries set last_message_at = now() where id = p_context_id;
  end if;
  return v_id;
end;
$function$
