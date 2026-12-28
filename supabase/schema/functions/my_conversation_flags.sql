-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_conversation_flags()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  return coalesce((select jsonb_agg(x order by x.last_at desc nulls last) from (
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
           null::uuid as peer_id,
           (mine.pinned_at is not null) as pinned,
           mine.muted as muted,
           (mine.archived_at is not null) as archived
      from public.members me
      join public.conversation_participants mine
        on mine.member_id = me.id and mine.left_at is null
       and (mine.pinned_at is not null or mine.muted or mine.archived_at is not null)
      join public.conversations c on c.id = mine.conversation_id
      join public.workspaces w on w.id = c.workspace_id
      left join lateral (
        select n.body, n.created_at from public.member_notes n
         where n.conversation_id = c.id order by n.created_at desc limit 1) last on true
     where me.user_id = auth.uid() and me.status = 'active'
       and public.feature_effective(c.workspace_id, 'memberNotifications')
  ) x), '[]'::jsonb);
end;
$function$
