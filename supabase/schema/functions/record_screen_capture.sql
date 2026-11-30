-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_screen_capture(p_kind text, p_context_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_workspace uuid;
  v_notice uuid;
begin
  perform public.mcp_require_native();
  if p_kind = 'conversation' then
    select c.workspace_id into v_workspace
      from public.conversations c
      join public.conversation_participants p on p.conversation_id = c.id and p.left_at is null
      join public.members m on m.id = p.member_id
     where c.id = p_context_id and m.user_id = auth.uid() and m.status = 'active';
    if v_workspace is null then raise exception 'not in this conversation'; end if;
  elsif p_kind = 'account_conversation' then
    if not exists (select 1 from public.account_conversations c
                    where c.id = p_context_id and auth.uid() in (c.user_a, c.user_b)) then
      raise exception 'conversation unavailable';
    end if;
  elsif p_kind = 'inquiry' then
    if public.inquiry_role(p_context_id) is null then raise exception 'inquiry unavailable'; end if;
    select workspace_id into v_workspace from public.space_inquiries where id = p_context_id;
  else
    raise exception 'unknown context';
  end if;
  -- A space that switched the protection off is not told about captures.
  if v_workspace is not null
     and not public.feature_effective(v_workspace, 'captureProtection') then
    return;
  end if;
  -- One notice per person and context in ten seconds: a burst of
  -- screenshots is one fact.
  if exists (select 1 from public.message_events
              where actor_user_id = auth.uid() and event = 'captured'
                and detail->>'context_id' = p_context_id::text
                and created_at > now() - interval '10 seconds') then
    return;
  end if;
  v_notice := public.post_context_notice(p_kind, p_context_id,
    jsonb_build_object('kind', 'captured',
                       'actor_name', public.account_display_name(auth.uid()),
                       'at', now()),
    'Took a screenshot');
  insert into public.message_events (message_kind, message_id, event, actor_user_id, detail)
  values (case p_kind when 'conversation' then 'member_note'
                      when 'account_conversation' then 'account_message'
                      else 'inquiry_message' end,
          v_notice, 'captured', auth.uid(),
          jsonb_build_object('context_kind', p_kind, 'context_id', p_context_id));
end;
$function$
