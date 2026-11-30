-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_inquiries(p_workspace uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if not public.inquiry_host(p_workspace, auth.uid()) then
    raise exception 'hosts only';
  end if;
  return coalesce((select jsonb_agg(x order by x.last_at desc, x.id desc) from (
    select i.id, i.workspace_id, w.name as workspace_name, i.closed_at,
           i.requester_user_id,
           public.account_display_name(i.requester_user_id) as requester_name,
           coalesce(last.body, '') as last_body,
           coalesce(last.created_at, i.last_message_at) as last_at,
           (select count(*)::int from public.space_inquiry_messages q
             where q.inquiry_id = i.id
               and q.author_user_id is not distinct from i.requester_user_id
               and q.read_by_hosts_at is null) as unread
      from public.space_inquiries i
      join public.workspaces w on w.id = i.workspace_id
      left join lateral (
        select q.body, q.created_at from public.space_inquiry_messages q
         where q.inquiry_id = i.id order by q.created_at desc, q.id desc limit 1) last on true
     where i.workspace_id = p_workspace
     order by i.last_message_at desc limit 200) x), '[]'::jsonb);
end;
$function$
