-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_inbox()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  return coalesce((select jsonb_agg(x order by x.last_at desc nulls last) from (
    select * from (
      select 'space'::text as context_kind, c.id as context_id, c.workspace_id,
             w.name as workspace_name,
             case when c.kind = 'group' then coalesce(c.title, '')
                  else coalesce((select coalesce(nullif(p.display_name, ''), om.managed_name, '')
                                   from public.conversation_participants op
                                   join public.members om on om.id = op.member_id
                                   left join public.profiles p on p.id = om.user_id
                                  where op.conversation_id = c.id and op.member_id <> me.id
                                  limit 1), '') end as title,
             left(coalesce(last.body, ''), 64) as last_body,
             coalesce(last.created_at, c.last_message_at) as last_at,
             (select count(*)::int from public.member_notes n
               where n.conversation_id = c.id and n.from_member_id <> me.id
                 and n.notice ->> 'kind' is distinct from 'whatsapp' and n.created_at > coalesce(mine.last_read_at, '-infinity')) as unread,
             null::uuid as peer_id
        from public.members me
        join public.conversation_participants mine
          on mine.member_id = me.id and mine.left_at is null and mine.archived_at is null
        join public.conversations c on c.id = mine.conversation_id
        join public.workspaces w on w.id = c.workspace_id
        left join lateral (
          select n.body, n.created_at from public.member_notes n
           where n.conversation_id = c.id order by n.created_at desc limit 1) last on true
       where me.user_id = auth.uid() and me.status = 'active'
         and public.feature_effective(c.workspace_id, 'memberNotifications')
      union all
      select 'account', c.id, null::uuid, null::text,
             public.account_display_name(case when c.user_a = auth.uid() then c.user_b else c.user_a end),
             left(coalesce(last.body, ''), 64),
             coalesce(last.created_at, c.updated_at),
             (select count(*)::int from public.account_messages m
               where m.conversation_id = c.id and m.read_at is null
                 and m.author_id is distinct from auth.uid()),
             case when c.user_a = auth.uid() then c.user_b else c.user_a end
        from public.account_conversations c
        left join lateral (
          select m.body, m.created_at from public.account_messages m
           where m.conversation_id = c.id order by m.created_at desc, m.id desc limit 1) last on true
       where auth.uid() in (c.user_a, c.user_b)
         and (c.request_state = 'accepted' or c.requested_by = auth.uid())
      union all
      select 'inquiry_out', i.id, i.workspace_id, w.name, w.name,
             left(coalesce(last.body, ''), 64),
             coalesce(last.created_at, i.last_message_at),
             (select count(*)::int from public.space_inquiry_messages q
               where q.inquiry_id = i.id and q.read_by_requester_at is null
                 and q.author_user_id is distinct from auth.uid()),
             null::uuid
        from public.space_inquiries i
        join public.workspaces w on w.id = i.workspace_id
        left join lateral (
          select q.body, q.created_at from public.space_inquiry_messages q
           where q.inquiry_id = i.id order by q.created_at desc, q.id desc limit 1) last on true
       where i.requester_user_id = auth.uid()
      union all
      select 'inquiry_in', i.id, i.workspace_id, w.name,
             public.account_display_name(i.requester_user_id),
             left(coalesce(last.body, ''), 64),
             coalesce(last.created_at, i.last_message_at),
             (select count(*)::int from public.space_inquiry_messages q
               where q.inquiry_id = i.id and q.read_by_hosts_at is null
                 and q.author_user_id is not distinct from i.requester_user_id),
             null::uuid
        from public.space_inquiries i
        join public.workspaces w on w.id = i.workspace_id
        left join lateral (
          select q.body, q.created_at from public.space_inquiry_messages q
           where q.inquiry_id = i.id order by q.created_at desc, q.id desc limit 1) last on true
       where public.inquiry_host(i.workspace_id, auth.uid())
         and public.feature_operation_allowed(i.workspace_id, 'spaceInquiries', 'service_existing')
    ) ctx
    order by last_at desc nulls last
    limit 300) x), '[]'::jsonb);
end;
$function$
