-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_account_messages(p_conversation uuid, p_before_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_before_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if auth.uid() is null or not exists (select 1 from public.account_conversations
                                        where id = p_conversation and auth.uid() in (user_a, user_b)) then
    raise exception 'conversation unavailable';
  end if;
  if (p_before_at is null) <> (p_before_id is null) then raise exception 'invalid cursor'; end if;
  return coalesce((select jsonb_agg(x order by x.created_at desc, x.id desc) from (
    select m.id, m.body, m.created_at, m.author_id = auth.uid() as is_mine,
           public.account_display_name(m.author_id) as author_name,
           m.read_at, m.no_forward, m.forwarded_from, m.notice
      from public.account_messages m
     where m.conversation_id = p_conversation
       and (p_before_at is null or (m.created_at, m.id) < (p_before_at, p_before_id))
     order by m.created_at desc, m.id desc limit 50) x), '[]'::jsonb);
end;
$function$
