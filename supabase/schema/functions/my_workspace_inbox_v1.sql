-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_workspace_inbox_v1(p_before_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_before_key text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_size int;
  v_rows jsonb;
  v_more boolean;
  v_last jsonb;
begin
  perform public.mcp_require_native();
  v_me := auth.uid();
  if v_me is null then raise exception 'not authenticated'; end if;
  if not exists (select 1 from public.installation_identity i
                  where 'workspace_host' = any (i.roles)) then
    raise exception 'this installation hosts no workspace' using errcode = '0A000';
  end if;
  if (p_before_at is null) <> (p_before_key is null) then
    raise exception 'a cursor is a time and a key, or nothing' using errcode = '22023';
  end if;
  if p_before_key is not null
     and p_before_key !~ '^(space|inquiry_out|inquiry_in):[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    raise exception 'the cursor does not belong to this inbox' using errcode = '22023';
  end if;
  v_size := (public.setting_value(null::uuid, 'messaging.inbox_page_size') #>> '{}')::int;

  select coalesce(jsonb_agg(to_jsonb(x) - 'sort_key' order by x.last_at desc, x.sort_key collate "C" desc),
                  '[]'::jsonb)
    into v_rows
    from (select ctx.*
            from (select 'space'::text as context_kind, c.id as context_id, c.workspace_id,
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
                         null::uuid as peer_id,
                         w.network_id as workspace_ref,
                         (mine.pinned_at is not null) as pinned,
                         mine.muted as muted,
                         (mine.archived_at is not null) as archived,
                         'space:' || c.id::text as sort_key
                    from public.members me
                    join public.conversation_participants mine
                      on mine.member_id = me.id and mine.left_at is null
                    join public.conversations c on c.id = mine.conversation_id
                    join public.workspaces w on w.id = c.workspace_id
                    left join lateral (
                      select n.body, n.created_at from public.member_notes n
                       where n.conversation_id = c.id
                       order by n.created_at desc, n.id desc limit 1) last on true
                   where me.user_id = v_me and me.status = 'active'
                     and public.feature_effective(c.workspace_id, 'memberNotifications')
                  union all
                  select 'inquiry_out', i.id, i.workspace_id, w.name, w.name,
                         left(coalesce(last.body, ''), 64),
                         coalesce(last.created_at, i.last_message_at),
                         (select count(*)::int from public.space_inquiry_messages q
                           where q.inquiry_id = i.id and q.read_by_requester_at is null
                             and q.author_user_id is distinct from v_me),
                         null::uuid, w.network_id, null::boolean, null::boolean, null::boolean,
                         'inquiry_out:' || i.id::text
                    from public.space_inquiries i
                    join public.workspaces w on w.id = i.workspace_id
                    left join lateral (
                      select q.body, q.created_at from public.space_inquiry_messages q
                       where q.inquiry_id = i.id
                       order by q.created_at desc, q.id desc limit 1) last on true
                   where i.requester_user_id = v_me
                  union all
                  select 'inquiry_in', i.id, i.workspace_id, w.name,
                         public.account_display_name(i.requester_user_id),
                         left(coalesce(last.body, ''), 64),
                         coalesce(last.created_at, i.last_message_at),
                         (select count(*)::int from public.space_inquiry_messages q
                           where q.inquiry_id = i.id and q.read_by_hosts_at is null
                             and q.author_user_id is not distinct from i.requester_user_id),
                         null::uuid, w.network_id, null::boolean, null::boolean, null::boolean,
                         'inquiry_in:' || i.id::text
                    from public.space_inquiries i
                    join public.workspaces w on w.id = i.workspace_id
                    left join lateral (
                      select q.body, q.created_at from public.space_inquiry_messages q
                       where q.inquiry_id = i.id
                       order by q.created_at desc, q.id desc limit 1) last on true
                   where public.inquiry_host(i.workspace_id, v_me)
                     and public.feature_operation_allowed(i.workspace_id, 'spaceInquiries', 'service_existing')) ctx
           where p_before_at is null
              or ctx.last_at < p_before_at
              or (ctx.last_at = p_before_at and ctx.sort_key collate "C" < p_before_key collate "C")
           order by ctx.last_at desc, ctx.sort_key collate "C" desc
           limit v_size + 1) x;

  v_more := jsonb_array_length(v_rows) > v_size;
  if v_more then
    v_rows := v_rows - v_size;
    v_last := v_rows -> (v_size - 1);
  end if;
  return jsonb_build_object(
    'schema_version', 1,
    'source_role', 'workspace_host',
    'installation_id', public.installation_id(),
    'items', v_rows,
    'next_cursor', case when v_more then jsonb_build_object(
      'before_at', v_last -> 'last_at',
      'before_key', (v_last ->> 'context_kind') || ':' || (v_last ->> 'context_id')) end,
    'has_more', v_more);
end;
$function$
