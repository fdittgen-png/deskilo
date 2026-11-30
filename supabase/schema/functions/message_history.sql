-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.message_history(p_kind text, p_message_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_src jsonb;
  v_rows jsonb := '[]'::jsonb;
begin
  perform public.mcp_require_native();
  v_src := public.message_source(p_kind, p_message_id);
  if v_src is null then raise exception 'message unavailable'; end if;

  v_rows := v_rows || jsonb_build_array(jsonb_build_object(
    'event', 'sent', 'at', v_src->'sent_at', 'actor_name', v_src->>'author_name',
    'detail', '{}'::jsonb));
  if jsonb_typeof(v_src->'forwarded_from') = 'object' then
    v_rows := v_rows || jsonb_build_array(jsonb_build_object(
      'event', 'forwarded_from', 'at', v_src->'forwarded_from'->'sent_at',
      'actor_name', v_src->'forwarded_from'->>'author_name',
      'detail', v_src->'forwarded_from'));
  end if;

  if p_kind = 'member_note' then
    if v_src->>'to_member_id' is not null then
      if v_src->>'read_at' is not null then
        v_rows := v_rows || jsonb_build_array(jsonb_build_object(
          'event', 'read', 'at', v_src->'read_at',
          'actor_name', (select coalesce(nullif(p.display_name, ''), m.managed_name, '')
                           from public.members m left join public.profiles p on p.id = m.user_id
                          where m.id = (v_src->>'to_member_id')::uuid),
          'detail', '{}'::jsonb));
      end if;
    elsif v_src->>'context_id' is not null then
      -- A group keeps one read watermark per participant (0125).
      v_rows := v_rows || coalesce((select jsonb_agg(jsonb_build_object(
          'event', 'read', 'at', cp.last_read_at,
          'actor_name', coalesce(nullif(p.display_name, ''), m.managed_name, ''),
          'detail', jsonb_build_object('watermark', true)))
          from public.conversation_participants cp
          join public.members m on m.id = cp.member_id
          left join public.profiles p on p.id = m.user_id
         where cp.conversation_id = (v_src->>'context_id')::uuid
           and cp.member_id <> (v_src->>'from_member_id')::uuid
           and cp.last_read_at >= (v_src->>'sent_at')::timestamptz), '[]'::jsonb);
    end if;
  elsif p_kind = 'account_message' then
    if v_src->>'read_at' is not null then
      v_rows := v_rows || jsonb_build_array(jsonb_build_object(
        'event', 'read', 'at', v_src->'read_at',
        'actor_name', case when v_src->>'author_user_id' = auth.uid()::text
                           then public.account_display_name((v_src->>'peer_user_id')::uuid)
                           else public.account_display_name(auth.uid()) end,
        'detail', '{}'::jsonb));
    end if;
  else
    if (v_src->>'from_requester')::boolean and v_src->>'read_by_hosts_at' is not null then
      v_rows := v_rows || jsonb_build_array(jsonb_build_object(
        'event', 'read', 'at', v_src->'read_by_hosts_at',
        'actor_name', v_src->>'context_label',
        'detail', jsonb_build_object('by', 'hosts')));
    elsif not (v_src->>'from_requester')::boolean and v_src->>'read_by_requester_at' is not null then
      v_rows := v_rows || jsonb_build_array(jsonb_build_object(
        'event', 'read', 'at', v_src->'read_by_requester_at',
        'actor_name', public.account_display_name((v_src->>'requester_user_id')::uuid),
        'detail', jsonb_build_object('by', 'requester')));
    end if;
  end if;

  v_rows := v_rows || coalesce((select jsonb_agg(jsonb_build_object(
      'event', e.event, 'at', e.created_at,
      'actor_name', public.account_display_name(e.actor_user_id),
      'detail', e.detail) order by e.created_at)
      from public.message_events e
     where e.message_kind = p_kind and e.message_id = p_message_id), '[]'::jsonb);

  return (select jsonb_agg(r order by (r->>'at')::timestamptz nulls first)
            from jsonb_array_elements(v_rows) r);
end;
$function$
