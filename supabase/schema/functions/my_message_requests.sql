-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_message_requests()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  return coalesce((select jsonb_agg(x order by x.at desc) from (
    select c.id as conversation_id, c.requested_by as user_id,
           public.account_display_name(c.requested_by) as name,
           coalesce((select m.body from public.account_messages m
                      where m.conversation_id = c.id order by m.created_at, m.id limit 1), '') as body,
           c.updated_at as at
      from public.account_conversations c
     where auth.uid() in (c.user_a, c.user_b) and c.requested_by <> auth.uid()
       and c.request_state = 'pending'
       and not public.account_blocked_between(auth.uid(), c.requested_by)
     order by c.updated_at desc limit 50) x), '[]'::jsonb);
end;
$function$
