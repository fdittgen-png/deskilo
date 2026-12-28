-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_conversations(p_workspace_id uuid, p_include_archived boolean DEFAULT false)
 RETURNS TABLE(id uuid, kind text, title text, avatar_path text, other_member_id uuid, last_body text, last_at timestamp with time zone, last_from_member_id uuid, unread integer, participant_count integer, pinned_at timestamp with time zone, muted boolean, archived_at timestamp with time zone)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_me public.members;
begin
  v_me := public.my_active_member(p_workspace_id);
  return query
  select c.id,
         c.kind,
         c.title,
         c.avatar_path,
         (select p2.member_id from public.conversation_participants p2
           where p2.conversation_id = c.id and p2.member_id <> v_me.id
           limit 1) as other_member_id,
         coalesce(last.body, '') as last_body,
         coalesce(last.created_at, c.last_message_at) as last_at,
         last.from_member_id,
         (select count(*)::int from public.member_notes n
           where n.conversation_id = c.id
             and n.from_member_id <> v_me.id
             and n.notice ->> 'kind' is distinct from 'whatsapp' and n.created_at > coalesce(mine.last_read_at, '-infinity'))
           as unread,
         (select count(*)::int from public.conversation_participants p3
           where p3.conversation_id = c.id and p3.left_at is null)
           as participant_count,
         mine.pinned_at,
         mine.muted,
         mine.archived_at
    from public.conversations c
    join public.conversation_participants mine
      on mine.conversation_id = c.id and mine.member_id = v_me.id
    left join lateral (
      select n.body, n.created_at, n.from_member_id
        from public.member_notes n
       where n.conversation_id = c.id
       order by n.created_at desc
       limit 1
    ) last on true
   where c.workspace_id = p_workspace_id
     and mine.left_at is null
     and (p_include_archived or mine.archived_at is null)
   order by (mine.pinned_at is not null) desc, mine.pinned_at desc,
            c.last_message_at desc;
end;
$function$
