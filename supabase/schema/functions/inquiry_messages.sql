-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.inquiry_messages(p_inquiry uuid, p_before_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_before_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if public.inquiry_role(p_inquiry) is null then raise exception 'inquiry unavailable'; end if;
  if (p_before_at is null) <> (p_before_id is null) then raise exception 'invalid cursor'; end if;
  return coalesce((select jsonb_agg(x order by x.created_at desc, x.id desc) from (
    select q.id, q.body, q.created_at,
           q.author_user_id = auth.uid() as is_mine,
           public.account_display_name(q.author_user_id) as author_name,
           q.author_user_id is not distinct from i.requester_user_id as from_requester,
           case when q.author_user_id is not distinct from i.requester_user_id
                then q.read_by_hosts_at else q.read_by_requester_at end as read_at,
           q.no_forward, q.forwarded_from, q.notice
      from public.space_inquiry_messages q
      join public.space_inquiries i on i.id = q.inquiry_id
     where q.inquiry_id = p_inquiry
       and (p_before_at is null or (q.created_at, q.id) < (p_before_at, p_before_id))
     order by q.created_at desc, q.id desc limit 50) x), '[]'::jsonb);
end;
$function$
