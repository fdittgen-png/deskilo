-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_account_inbox_v1(p_before_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_before_key text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_size int;
  v_rows jsonb;
  v_more boolean;
  v_last jsonb;
begin
  perform public.mcp_require_native();
  v_me := auth.uid();
  if v_me is null then raise exception 'not authenticated'; end if;
  if not exists (select 1 from public.installation_identity i
                  where 'personal_home' = any (i.roles)) then
    raise exception 'this installation is no personal home' using errcode = '0A000';
  end if;
  if (p_before_at is null) <> (p_before_key is null) then
    raise exception 'a cursor is a time and a key, or nothing' using errcode = '22023';
  end if;
  if p_before_key is not null
     and p_before_key !~ '^(account|account_group):[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    raise exception 'the cursor does not belong to this inbox' using errcode = '22023';
  end if;
  v_size := (public.setting_value(null::uuid, 'messaging.inbox_page_size') #>> '{}')::int;

  select coalesce(jsonb_agg(to_jsonb(x) - 'sort_key' order by x.last_at desc, x.sort_key collate "C" desc),
                  '[]'::jsonb)
    into v_rows
    from (select ctx.*
            from (select 'account'::text as context_kind, c.id as context_id,
                         null::uuid as workspace_id, null::text as workspace_name,
                         public.account_display_name(
                           case when c.user_a = v_me then c.user_b else c.user_a end) as title,
                         left(coalesce(last.body, ''), 64) as last_body,
                         coalesce(last.created_at, c.updated_at) as last_at,
                         (select count(*)::int from public.account_messages m
                           where m.conversation_id = c.id and m.read_at is null
                             and m.author_id is distinct from v_me) as unread,
                         case when c.user_a = v_me then c.user_b else c.user_a end as peer_id,
                         null::int as member_count,
                         'account:' || c.id::text as sort_key
                    from public.account_conversations c
                    left join lateral (
                      select m.body, m.created_at from public.account_messages m
                       where m.conversation_id = c.id
                       order by m.created_at desc, m.id desc limit 1) last on true
                   where v_me in (c.user_a, c.user_b)
                     and (c.request_state = 'accepted' or c.requested_by = v_me)
                  union all
                  select 'account_group', g.id, null::uuid, null::text, g.title,
                         left(coalesce(last.body, ''), 64),
                         coalesce(last.created_at, g.last_message_at),
                         (select count(*)::int from public.account_group_messages n
                           where n.group_id = g.id and n.author_id is distinct from v_me
                             and n.created_at > coalesce(me.last_read_at, me.joined_at)),
                         null::uuid,
                         (select count(*)::int from public.account_group_members o
                           where o.group_id = g.id and o.left_at is null),
                         'account_group:' || g.id::text
                    from public.account_group_members me
                    join public.account_groups g on g.id = me.group_id
                    left join lateral (
                      select n.body, n.created_at from public.account_group_messages n
                       where n.group_id = g.id
                       order by n.created_at desc, n.id desc limit 1) last on true
                   where me.user_id = v_me and me.left_at is null) ctx
           where p_before_at is null
              or ctx.last_at < p_before_at
              or (ctx.last_at = p_before_at and ctx.sort_key collate "C" < p_before_key collate "C")
           order by ctx.last_at desc, ctx.sort_key collate "C" desc
           limit v_size + 1) x;

  v_more := jsonb_array_length(v_rows) > v_size;
  if v_more then
    v_rows := v_rows - v_size;
    v_last := v_rows -> (v_size - 1);
  end if;
  return jsonb_build_object(
    'schema_version', 1,
    'source_role', 'personal_home',
    'installation_id', public.installation_id(),
    'items', v_rows,
    'next_cursor', case when v_more then jsonb_build_object(
      'before_at', v_last -> 'last_at',
      'before_key', (v_last ->> 'context_kind') || ':' || (v_last ->> 'context_id')) end,
    'has_more', v_more);
end;
$function$
