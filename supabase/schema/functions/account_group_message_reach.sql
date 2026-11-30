-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.account_group_message_reach(p_message uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  m public.account_group_messages;
begin
  perform public.mcp_require_native();
  select * into m from public.account_group_messages where id = p_message;
  if m.id is null or m.author_id is distinct from auth.uid() then
    raise exception 'only the author sees who a message reached';
  end if;
  return jsonb_build_object(
    'sent_at', m.created_at,
    'readers', coalesce((select jsonb_agg(jsonb_build_object(
                'member_id', x.user_id, 'name', public.account_display_name(x.user_id),
                'read_at', x.last_read_at) order by x.last_read_at)
              from public.account_group_members x
             where x.group_id = m.group_id and x.left_at is null and x.user_id <> m.author_id
               and x.last_read_at >= m.created_at), '[]'::jsonb),
    'pending', coalesce((select jsonb_agg(jsonb_build_object(
                'member_id', x.user_id, 'name', public.account_display_name(x.user_id)))
              from public.account_group_members x
             where x.group_id = m.group_id and x.left_at is null and x.user_id <> m.author_id
               and (x.last_read_at is null or x.last_read_at < m.created_at)), '[]'::jsonb));
end;
$function$
