-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.message_info(p_message_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  n public.member_notes;
begin
  perform public.mcp_require_native();
  select * into n from public.member_notes where id = p_message_id;
  if n.id is null or n.conversation_id is null then raise exception 'message unavailable'; end if;
  if not exists (select 1 from public.members m
                  where m.id = n.from_member_id and m.user_id = auth.uid()) then
    raise exception 'only the author sees who a message reached';
  end if;
  return jsonb_build_object(
    'sent_at', n.created_at,
    'readers', coalesce((
      select jsonb_agg(jsonb_build_object('member_id', p.member_id, 'read_at', p.last_read_at)
                       order by p.last_read_at)
        from public.conversation_participants p
       where p.conversation_id = n.conversation_id and p.left_at is null
         and p.member_id <> n.from_member_id and p.last_read_at is not null
         and p.last_read_at >= n.created_at), '[]'::jsonb),
    'pending', coalesce((
      select jsonb_agg(p.member_id)
        from public.conversation_participants p
       where p.conversation_id = n.conversation_id and p.left_at is null
         and p.member_id <> n.from_member_id
         and (p.last_read_at is null or p.last_read_at < n.created_at)), '[]'::jsonb));
end;
$function$
