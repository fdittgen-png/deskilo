-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_group_inbox()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  return coalesce((select jsonb_agg(x order by x.last_at desc nulls last) from (
    select 'account_group'::text as context_kind, g.id as context_id,
           null::uuid as workspace_id, null::text as workspace_name,
           g.title as title,
           left(coalesce(last.body, ''), 64) as last_body,
           coalesce(last.created_at, g.last_message_at) as last_at,
           (select count(*)::int from public.account_group_messages n
             where n.group_id = g.id and n.author_id is distinct from auth.uid()
               and n.created_at > coalesce(me.last_read_at, me.joined_at)) as unread,
           null::uuid as peer_id,
           (select count(*)::int from public.account_group_members c
             where c.group_id = g.id and c.left_at is null) as member_count
      from public.account_group_members me
      join public.account_groups g on g.id = me.group_id
      left join lateral (
        select n.body, n.created_at from public.account_group_messages n
         where n.group_id = g.id order by n.created_at desc, n.id desc limit 1) last on true
     where me.user_id = auth.uid() and me.left_at is null
     limit 200) x), '[]'::jsonb);
end;
$function$
