-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.message_marks_in(p_context_kind text, p_context_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_kind text;
  v_ids uuid[];
  v_edited uuid[];
  v_none jsonb := jsonb_build_object('reactions', '[]'::jsonb, 'starred', '[]'::jsonb, 'edited', '[]'::jsonb);
begin
  perform public.mcp_require_native();
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  if p_context_kind = 'conversation' then
    v_kind := 'member_note';
    if not exists (
      select 1 from public.conversation_participants p
        join public.members m on m.id = p.member_id
       where p.conversation_id = p_context_id and m.user_id = auth.uid() and m.status = 'active'
    ) then return v_none; end if;
    select coalesce(array_agg(id), '{}'), coalesce(array_agg(id) filter (where edited_at is not null), '{}')
      into v_ids, v_edited from public.member_notes where conversation_id = p_context_id;
  elsif p_context_kind = 'account_conversation' then
    v_kind := 'account_message';
    if not exists (select 1 from public.account_conversations c
                    where c.id = p_context_id and auth.uid() in (c.user_a, c.user_b)) then
      return v_none;
    end if;
    select coalesce(array_agg(id), '{}'), coalesce(array_agg(id) filter (where edited_at is not null), '{}')
      into v_ids, v_edited from public.account_messages where conversation_id = p_context_id;
  elsif p_context_kind = 'account_group' then
    v_kind := 'group_message';
    if not public.account_group_member(p_context_id) then return v_none; end if;
    select coalesce(array_agg(id), '{}'), coalesce(array_agg(id) filter (where edited_at is not null), '{}')
      into v_ids, v_edited from public.account_group_messages where group_id = p_context_id;
  elsif p_context_kind = 'inquiry' then
    v_kind := 'inquiry_message';
    if public.inquiry_role(p_context_id) is null then return v_none; end if;
    select coalesce(array_agg(id), '{}'), coalesce(array_agg(id) filter (where edited_at is not null), '{}')
      into v_ids, v_edited from public.space_inquiry_messages where inquiry_id = p_context_id;
  else
    raise exception 'unknown context';
  end if;
  return jsonb_build_object(
    'reactions', coalesce((
      select jsonb_agg(jsonb_build_object(
               'message_id', r.message_id, 'emoji', r.emoji,
               'count', r.cnt, 'mine', r.mine))
        from (
          select message_id, emoji, count(*) as cnt, bool_or(user_id = auth.uid()) as mine
            from public.message_reactions
           where message_kind = v_kind and message_id = any(v_ids)
           group by message_id, emoji
        ) r), '[]'::jsonb),
    'starred', coalesce((
      select jsonb_agg(message_id) from public.message_stars
       where message_kind = v_kind and message_id = any(v_ids) and user_id = auth.uid()), '[]'::jsonb),
    'edited', to_jsonb(v_edited));
end;
$function$
