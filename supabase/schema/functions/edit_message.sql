-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.edit_message(p_kind text, p_message_id uuid, p_body text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_body text := btrim(coalesce(p_body, ''));
  v_done int;
begin
  perform public.mcp_require_native();
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  if length(v_body) = 0 then raise exception 'empty message'; end if;
  if p_kind = 'member_note' then
    if length(v_body) > 500 then raise exception 'message too long'; end if;
    update public.member_notes n set body = v_body, edited_at = now()
     where n.id = p_message_id and n.notice is null
       and n.created_at > now() - make_interval(mins => case
         when public.is_member_of(n.workspace_id)
           then (public.setting_value(n.workspace_id, 'messaging.edit_window_minutes') #>> '{}')::int
         else (public.setting_value(null, 'messaging.edit_window_minutes') #>> '{}')::int end)
       and exists (select 1 from public.members m
                    where m.id = n.from_member_id and m.user_id = auth.uid());
  elsif p_kind = 'account_message' then
    if length(v_body) > 4000 then raise exception 'message too long'; end if;
    update public.account_messages a set body = v_body, edited_at = now()
     where a.id = p_message_id and a.author_id = auth.uid() and a.notice is null
       and a.created_at > now() - make_interval(mins => (public.setting_value(null, 'messaging.edit_window_minutes') #>> '{}')::int);
  elsif p_kind = 'inquiry_message' then
    if length(v_body) > 4000 then raise exception 'message too long'; end if;
    update public.space_inquiry_messages q set body = v_body, edited_at = now()
     where q.id = p_message_id and q.author_user_id = auth.uid() and q.notice is null
       and q.created_at > now() - make_interval(mins => (public.setting_value(null, 'messaging.edit_window_minutes') #>> '{}')::int);
  elsif p_kind = 'group_message' then
    if length(v_body) > 4000 then raise exception 'message too long'; end if;
    update public.account_group_messages g set body = v_body, edited_at = now()
     where g.id = p_message_id and g.author_id = auth.uid() and g.notice is null
       and g.created_at > now() - make_interval(mins => (public.setting_value(null, 'messaging.edit_window_minutes') #>> '{}')::int)
       and public.account_group_member(g.group_id);
  else
    raise exception 'unknown message kind';
  end if;
  get diagnostics v_done = row_count;
  if v_done = 0 then raise exception 'this message can no longer be edited'; end if;
end;
$function$
