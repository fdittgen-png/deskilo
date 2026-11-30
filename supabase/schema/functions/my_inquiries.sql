-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_inquiries()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  return coalesce((select jsonb_agg(x order by x.last_at desc, x.id desc) from (
    select i.id, i.workspace_id, w.name as workspace_name, i.closed_at,
           coalesce(last.body, '') as last_body,
           coalesce(last.created_at, i.last_message_at) as last_at,
           (select count(*)::int from public.space_inquiry_messages q
             where q.inquiry_id = i.id
               and q.author_user_id is distinct from auth.uid()
               and q.read_by_requester_at is null) as unread
      from public.space_inquiries i
      join public.workspaces w on w.id = i.workspace_id
      left join lateral (
        select q.body, q.created_at from public.space_inquiry_messages q
         where q.inquiry_id = i.id order by q.created_at desc, q.id desc limit 1) last on true
     where i.requester_user_id = auth.uid()
     order by i.last_message_at desc limit 200) x), '[]'::jsonb);
end;
$function$
