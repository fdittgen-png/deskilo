-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.message_source(p_kind text, p_message_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v jsonb;
begin
  if p_kind = 'member_note' then
    select jsonb_build_object(
             'workspace_id', n.workspace_id,
             'author_user_id', m.user_id,
             'author_name', coalesce(nullif(p.display_name, ''), m.managed_name, ''),
             'body', n.body, 'sent_at', n.created_at,
             'no_forward', n.no_forward, 'is_notice', n.notice is not null,
             'forwarded_from', n.forwarded_from,
             'context_kind', 'conversation', 'family', 'space',
             'context_id', n.conversation_id,
             'context_label', w.name || coalesce(' · ' || c.title, ''),
             'from_member_id', n.from_member_id, 'to_member_id', n.to_member_id,
             'read_at', n.read_at)
      into v
      from public.member_notes n
      join public.workspaces w on w.id = n.workspace_id
      join public.members m on m.id = n.from_member_id
      left join public.profiles p on p.id = m.user_id
      left join public.conversations c on c.id = n.conversation_id
     where n.id = p_message_id
       and public.can_read_member_note(n.workspace_id, n.from_member_id, n.to_member_id,
                                       n.conversation_id, n.created_at);
  elsif p_kind = 'account_message' then
    select jsonb_build_object(
             'workspace_id', null,
             'author_user_id', a.author_id,
             'author_name', public.account_display_name(a.author_id),
             'body', a.body, 'sent_at', a.created_at,
             'no_forward', a.no_forward, 'is_notice', a.notice is not null,
             'forwarded_from', a.forwarded_from,
             'context_kind', 'account_conversation', 'family', 'account',
             'context_id', a.conversation_id, 'context_label', '',
             'peer_user_id', case when c.user_a = auth.uid() then c.user_b else c.user_a end,
             'read_at', a.read_at)
      into v
      from public.account_messages a
      join public.account_conversations c on c.id = a.conversation_id
     where a.id = p_message_id and auth.uid() in (c.user_a, c.user_b);
  elsif p_kind = 'group_message' then
    select jsonb_build_object(
             'workspace_id', null,
             'author_user_id', q.author_id,
             'author_name', public.account_display_name(q.author_id),
             'body', q.body, 'sent_at', q.created_at,
             'no_forward', q.no_forward, 'is_notice', q.notice is not null,
             'forwarded_from', q.forwarded_from,
             'context_kind', 'account_group', 'family', 'group',
             'context_id', q.group_id, 'context_label', g.title,
             'read_at', null)
      into v
      from public.account_group_messages q
      join public.account_groups g on g.id = q.group_id
     where q.id = p_message_id and public.account_group_member(q.group_id);
  elsif p_kind = 'inquiry_message' then
    select jsonb_build_object(
             'workspace_id', i.workspace_id,
             'author_user_id', q.author_user_id,
             'author_name', public.account_display_name(q.author_user_id),
             'body', q.body, 'sent_at', q.created_at,
             'no_forward', q.no_forward, 'is_notice', q.notice is not null,
             'forwarded_from', q.forwarded_from,
             'context_kind', 'inquiry', 'family', 'inquiry',
             'context_id', q.inquiry_id, 'context_label', w.name,
             'requester_user_id', i.requester_user_id,
             'from_requester', q.author_user_id is not distinct from i.requester_user_id,
             'read_by_requester_at', q.read_by_requester_at,
             'read_by_hosts_at', q.read_by_hosts_at)
      into v
      from public.space_inquiry_messages q
      join public.space_inquiries i on i.id = q.inquiry_id
      join public.workspaces w on w.id = i.workspace_id
     where q.id = p_message_id and public.inquiry_role(i.id) is not null;
  end if;
  return v;
end;
$function$
