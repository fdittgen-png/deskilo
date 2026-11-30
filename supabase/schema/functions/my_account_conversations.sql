-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_account_conversations(p_before_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_before_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native(); if auth.uid() is null then raise exception 'not authenticated'; end if;
  if (p_before_at is null) <> (p_before_id is null) then raise exception 'invalid cursor'; end if;
  return coalesce((select jsonb_agg(x order by x.updated_at desc, x.id desc) from (
    select c.id, c.updated_at,
           case when c.user_a = auth.uid() then c.user_b else c.user_a end as recipient,
           coalesce(p.display_name, '') as name,
           (select count(*)::int from public.account_messages m
             where m.conversation_id = c.id and m.read_at is null
               and m.author_id is distinct from auth.uid()) as unread
      from public.account_conversations c
      left join public.profiles p
        on p.id = case when c.user_a = auth.uid() then c.user_b else c.user_a end
     where auth.uid() in (c.user_a, c.user_b)
       and (c.request_state = 'accepted' or c.requested_by = auth.uid())
       and (p_before_at is null or (c.updated_at, c.id) < (p_before_at, p_before_id))
     order by c.updated_at desc, c.id desc limit 50) x), '[]'::jsonb);
end;
$function$
