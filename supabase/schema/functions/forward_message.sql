-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.forward_message(p_kind text, p_message_id uuid, p_target_kind text, p_target_id uuid, p_expected_account uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_src jsonb;
  v_from jsonb;
  v_new uuid;
  v_label text;
  v_actor text;
  v_conv public.conversations;
  v_inquiry public.space_inquiries;
  v_me uuid;
  v_other uuid;
begin
  perform public.mcp_require_native();
  if p_expected_account is not null and p_expected_account is distinct from auth.uid() then
    raise exception 'account changed';
  end if;
  v_src := public.message_source(p_kind, p_message_id);
  if v_src is null then raise exception 'message unavailable'; end if;
  if (v_src->>'is_notice')::boolean then raise exception 'a notice cannot be forwarded'; end if;
  if (v_src->>'no_forward')::boolean then raise exception 'the author locked this message'; end if;
  if v_src->>'workspace_id' is not null
     and not public.feature_effective((v_src->>'workspace_id')::uuid, 'messageForwarding') then
    raise exception 'forwarding is off in this space';
  end if;
  if p_target_kind = v_src->>'context_kind'
     and p_target_id::text = v_src->>'context_id' then
    raise exception 'already in this conversation';
  end if;
  if (select count(*) from public.message_events
       where actor_user_id = auth.uid() and event = 'forwarded'
         and created_at > now() - interval '1 minute') >= 30 then
    raise exception 'message limit reached';
  end if;
  v_from := jsonb_build_object(
    'kind', p_kind, 'message_id', p_message_id,
    'context_kind', v_src->>'family', 'context_label', v_src->>'context_label',
    'author_name', v_src->>'author_name', 'sent_at', v_src->'sent_at');

  if p_target_kind = 'conversation' then
    select * into v_conv from public.conversations where id = p_target_id;
    select p.member_id into v_me
      from public.conversation_participants p
      join public.members m on m.id = p.member_id
     where p.conversation_id = p_target_id and p.left_at is null
       and m.user_id = auth.uid() and m.status = 'active';
    if v_conv.id is null or v_me is null then raise exception 'not in this conversation'; end if;
    perform public.require_feature(v_conv.workspace_id, 'memberNotifications');
    if length(v_src->>'body') > 500 then
      raise exception 'message too long for this conversation';
    end if;
    if v_conv.kind = 'direct' then
      select member_id into v_other from public.conversation_participants
       where conversation_id = p_target_id and member_id <> v_me limit 1;
    end if;
    insert into public.member_notes
      (workspace_id, from_member_id, to_member_id, body, conversation_id, forwarded_from)
    values (v_conv.workspace_id, v_me, v_other, v_src->>'body', p_target_id, v_from)
    returning id into v_new;
    select w.name || coalesce(' · ' || v_conv.title, '') into v_label
      from public.workspaces w where w.id = v_conv.workspace_id;
  elsif p_target_kind = 'account_conversation' then
    if not exists (select 1 from public.account_conversations c
                    where c.id = p_target_id and auth.uid() in (c.user_a, c.user_b)) then
      raise exception 'conversation unavailable';
    end if;
    insert into public.account_messages (conversation_id, author_id, body, forwarded_from)
    values (p_target_id, auth.uid(), v_src->>'body', v_from)
    returning id into v_new;
    update public.account_conversations set updated_at = now() where id = p_target_id;
    -- A personal conversation is never named to the source.
    v_label := '';
  elsif p_target_kind = 'account_group' then
    if not public.account_group_member(p_target_id) then
      raise exception 'conversation unavailable';
    end if;
    insert into public.account_group_messages (group_id, author_id, body, forwarded_from)
    values (p_target_id, auth.uid(), v_src->>'body', v_from)
    returning id into v_new;
    update public.account_groups set last_message_at = now() where id = p_target_id;
    select g.title into v_label from public.account_groups g where g.id = p_target_id;
  elsif p_target_kind = 'inquiry' then
    select * into v_inquiry from public.space_inquiries where id = p_target_id;
    if v_inquiry.id is null or public.inquiry_role(p_target_id) is null then
      raise exception 'inquiry unavailable';
    end if;
    if v_inquiry.closed_at is not null then raise exception 'inquiry closed'; end if;
    if not public.feature_effective(v_inquiry.workspace_id, 'spaceInquiries') then
      raise exception 'inquiries unavailable';
    end if;
    insert into public.space_inquiry_messages (inquiry_id, author_user_id, body, forwarded_from)
    values (p_target_id, auth.uid(), v_src->>'body', v_from)
    returning id into v_new;
    update public.space_inquiries set last_message_at = now() where id = p_target_id;
    select w.name into v_label from public.workspaces w where w.id = v_inquiry.workspace_id;
  else
    raise exception 'unknown target';
  end if;

  v_actor := public.account_display_name(auth.uid());
  insert into public.message_events (message_kind, message_id, event, actor_user_id, detail)
  values (p_kind, p_message_id, 'forwarded', auth.uid(),
          jsonb_build_object('target_kind', p_target_kind, 'target_label', v_label,
                             'actor_name', v_actor));
  if v_src->>'context_id' is not null then
    perform public.post_context_notice(v_src->>'context_kind', (v_src->>'context_id')::uuid,
      jsonb_build_object('kind', 'forwarded', 'actor_name', v_actor,
                         'target_kind', p_target_kind, 'target_label', v_label,
                         'message_id', p_message_id, 'at', now()),
      'Forwarded a message');
  end if;
  return v_new;
end;
$function$
