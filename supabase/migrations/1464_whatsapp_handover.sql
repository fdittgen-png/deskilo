-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (an app of the last release calls none of the new functions; the new line of a conversation it shows as the plain sentence
-- "Went on in WhatsApp", because it does not know the kind of the notice, and the unread numbers it reads leave the line out)
--
-- Two people go on in WhatsApp from their conversation in DesKilo.
--
--   * whatsapp_handover_v1 says whether the two can, and gives the number of the other one only where "Who sees what" shows it
--     to the caller, or where the other one shared it with the caller alone. No number, a hidden one and a blocked person are
--     one answer.
--   * whatsapp_share_v1 shares the own number, and only it, with the other one of a conversation, and takes it back. A block
--     ends it, and who is blocked is not told. my_whatsapp_shares_v1 lists with whom, whatsapp_share_end_v1 takes it back from one of them.
--   * whatsapp_handover_note_v1 leaves one line in the conversation: who went on, and when. It rings nobody.
--   * whatsapp_ask_v1 asks the other one for a number with one ordinary message, once a week for the two.
-- Nothing is sent to WhatsApp by the server, and no table keeps a number or a text of it.

-- The definition p_def with the one place that matches p_pattern written as p_new; null unless there is exactly one.
create or replace function pg_temp.place_replace(p_def text, p_pattern text, p_new text)
returns text language plpgsql as $f$
begin
  if (select count(*) from regexp_matches(p_def, p_pattern, 'gi')) is distinct from 1 then return null; end if;
  return regexp_replace(p_def, p_pattern, p_new, 'i');
end;
$f$;
revoke execute on function pg_temp.place_replace(text, text, text) from public, anon;

-- The record that somebody asked, beside the other things that happen to a message. It is in the export of one's own data and
-- loses its person with the account, like every row of this table.
alter table public.message_events drop constraint message_events_event_check;
alter table public.message_events add constraint message_events_event_check
  check (event in ('sent', 'read', 'forwarded', 'deleted', 'captured', 'whatsapp_asked'));

-- Who the caller and the other one of a conversation are. Refuses everybody who may not read the conversation, assistants with
-- them, with the same words for one that does not exist. Not for callers: it names the account of the other one.
create or replace function public.whatsapp_handover_pair(p_kind text, p_conversation uuid,
  out workspace_id uuid, out other_user uuid, out my_member uuid, out other_member uuid, out is_two boolean,
  out request_state text, out requested_by uuid)
language plpgsql stable security definer set search_path = public as $fn$
begin
  perform public.mcp_require_native();
  if p_kind = 'conversation' then
    select c.workspace_id, p.member_id, c.kind = 'direct', 'accepted'
      into workspace_id, my_member, is_two, request_state
      from public.conversations c
      join public.conversation_participants p on p.conversation_id = c.id and p.left_at is null
      join public.members m on m.id = p.member_id and m.user_id = auth.uid() and m.status = 'active'
     where c.id = p_conversation;
    if my_member is null then
      raise exception 'conversation unavailable' using errcode = 'DKN01', detail = 'conversation';
    end if;
    if is_two then
      select p.member_id, m.user_id into other_member, other_user
        from public.conversation_participants p
        join public.members m on m.id = p.member_id
       where p.conversation_id = p_conversation and p.member_id <> my_member
       limit 1;
    end if;
  elsif p_kind = 'account_conversation' then
    select case when c.user_a = auth.uid() then c.user_b else c.user_a end, true, c.request_state, c.requested_by
      into other_user, is_two, request_state, requested_by
      from public.account_conversations c
     where c.id = p_conversation and auth.uid() in (c.user_a, c.user_b);
    if is_two is null then
      raise exception 'conversation unavailable' using errcode = 'DKN01', detail = 'conversation';
    end if;
  else
    raise exception 'unknown context' using errcode = 'DKN02', detail = 'kind';
  end if;
end;
$fn$;
revoke execute on function public.whatsapp_handover_pair(text, uuid) from public, anon, authenticated;

-- With whom a person shares their WhatsApp number beyond "Who sees what": one row for each person it is shared with. The number
-- itself stands in the profile and is read from there. ended_at says that the number is no longer given out although its owner
-- did not take it back: the owner goes on seeing the share, and no answer names the mark. Read and written by the functions
-- below only.
create table public.account_whatsapp_shares (
  owner_id uuid not null references auth.users(id) on delete cascade,
  shared_with uuid not null references auth.users(id) on delete cascade,
  since timestamptz not null default now(),
  ended_at timestamptz,
  primary key (owner_id, shared_with),
  check (owner_id <> shared_with)
);
create index account_whatsapp_shares_shared_with_idx on public.account_whatsapp_shares (shared_with);
select public.ensure_system_columns('account_whatsapp_shares');
select public.ensure_table_guards('public.account_whatsapp_shares');

-- One share or one block of the same two people at a time: a share that comes while a block is written waits for it. Not for
-- callers.
create or replace function public.whatsapp_pair_lock(p_a uuid, p_b uuid)
returns void language sql volatile security definer set search_path = public as $fn$
  select pg_advisory_xact_lock(hashtextextended('whatsapp_share:' || least(p_a, p_b)::text || greatest(p_a, p_b)::text, 0));
$fn$;
revoke execute on function public.whatsapp_pair_lock(uuid, uuid) from public, anon, authenticated;

-- A block ends what the two shared, and taking the block back does not bring it back. The share of the one who blocks goes. The
-- one towards them is only marked, because its owner would learn of the block from a share that is gone.
create or replace function public.whatsapp_shares_end_on_block()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  perform public.whatsapp_pair_lock(new.blocker, new.blocked);
  delete from public.account_whatsapp_shares s where s.owner_id = new.blocker and s.shared_with = new.blocked;
  update public.account_whatsapp_shares s set ended_at = now()
   where s.owner_id = new.blocked and s.shared_with = new.blocker and s.ended_at is null;
  return new;
end;
$fn$;
revoke execute on function public.whatsapp_shares_end_on_block() from public, anon, authenticated;
create trigger account_blocks_end_whatsapp_shares
  after insert on public.account_blocks
  for each row execute function public.whatsapp_shares_end_on_block();

-- Whether p_owner chose an audience for p_field that p_viewer belongs to. It knows nothing of a block: who asks for somebody
-- else asks account_field_visible_to. Not for callers.
create or replace function public.account_field_reaches(p_owner uuid, p_field text, p_viewer uuid)
returns boolean language plpgsql stable security definer set search_path = public as $fn$
declare v_audience text := public.account_audience_of(p_owner, p_field);
begin
  if v_audience = 'signed_in' then return true; end if;
  if v_audience = 'my_spaces' then
    return exists (
      select 1 from public.members a
        join public.members b on b.workspace_id = a.workspace_id
       where a.user_id = p_owner and b.user_id = p_viewer
         and a.status in ('active', 'paused')
         and b.status in ('active', 'paused'))
      or exists (
      select 1 from public.membership_facts f
       where f.user_id = p_owner and f.status in ('active', 'paused')
         and public.membership_fact_in_force(p_owner, f.network_id, array['active', 'paused'])
         and public.membership_fact_in_force(p_viewer, f.network_id, array['active', 'paused']));
  end if;
  if v_audience = 'chosen_spaces' then
    return exists (
      select 1 from public.account_field_audience_spaces s
        join public.members a on a.workspace_id = s.workspace_id
         and a.user_id = p_owner and a.status in ('active', 'paused')
        join public.members b on b.workspace_id = s.workspace_id
         and b.user_id = p_viewer and b.status in ('active', 'paused')
       where s.user_id = p_owner and s.field = p_field)
      or exists (
      select 1 from public.account_field_audience_spaces s
       where s.user_id = p_owner and s.field = p_field and s.workspace_id is null
         and public.membership_fact_in_force(p_owner, s.workspace_network_id, array['active', 'paused'])
         and public.membership_fact_in_force(p_viewer, s.workspace_network_id, array['active', 'paused']));
  end if;
  return false;
end;
$fn$;
revoke execute on function public.account_field_reaches(uuid, text, uuid) from public, anon, authenticated;

-- restates 0569: the audiences are asked of account_field_reaches; the answer is the same
create or replace function public.account_field_visible_to(p_owner uuid, p_field text, p_viewer uuid)
returns boolean language plpgsql stable security definer set search_path = public as $fn$
begin
  if p_owner is null or p_viewer is null then return false; end if;
  if p_owner = p_viewer then return true; end if;
  -- a block, either way, removes every field and the reachability
  if public.account_blocked_between(p_owner, p_viewer) then return false; end if;
  return public.account_field_reaches(p_owner, p_field, p_viewer);
end;
$fn$;
revoke execute on function public.account_field_visible_to(uuid, text, uuid) from public, anon, authenticated;

-- Whether the WhatsApp number of p_owner is for p_viewer: by "Who sees what", or because the owner shared it with this one
-- person; never across a block. Not for callers: it answers about two people it is told.
create or replace function public.whatsapp_shown_to(p_owner uuid, p_viewer uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select public.community_field_shown(p_owner, 'contact_channels', p_viewer)
      or (exists (select 1 from public.account_whatsapp_shares s where s.owner_id = p_owner and s.shared_with = p_viewer
                                                                      and s.ended_at is null)
          and not public.account_blocked_between(p_owner, p_viewer));
$fn$;
revoke execute on function public.whatsapp_shown_to(uuid, uuid) from public, anon, authenticated;

-- Shares the own WhatsApp number with the other one of an accepted conversation of two, or takes it back at once; answers
-- whether it is shared now, as its owner sees it. Somebody who blocked the caller changes nothing in the answer; the number is
-- then not given out until the owner shares anew after the block. Whom the caller blocked, who has no account or has not
-- accepted yet is refused with one and the same sentence.
create or replace function public.whatsapp_share_v1(p_kind text, p_conversation uuid, p_on boolean)
returns boolean language plpgsql security definer set search_path = public as $fn$
declare
  v_me uuid := auth.uid();
  v_pair record;
  v_ended timestamptz;
begin
  select * into v_pair from public.whatsapp_handover_pair(p_kind, p_conversation);
  if p_on is null then
    raise exception 'on or off' using errcode = 'DKN02', detail = 'on';
  end if;
  if not p_on then
    delete from public.account_whatsapp_shares where owner_id = v_me and shared_with = v_pair.other_user;
    return false;
  end if;
  if not exists (select 1 from public.profiles p where p.id = v_me and btrim(coalesce(p.whatsapp, '')) <> '') then
    raise exception 'whatsapp number missing' using errcode = 'DKN03', detail = 'whatsapp_number_missing';
  end if;
  perform public.whatsapp_pair_lock(v_me, v_pair.other_user);
  if not v_pair.is_two or v_pair.other_user is null or v_pair.request_state <> 'accepted'
     or (v_pair.workspace_id is not null and not public.feature_effective(v_pair.workspace_id, 'whatsappIntegration'))
     or exists (select 1 from public.account_blocks b where b.blocker = v_me and b.blocked = v_pair.other_user) then
    raise exception 'whatsapp unavailable' using errcode = 'DKN03', detail = 'whatsapp_unavailable';
  end if;
  if public.account_blocked_between(v_me, v_pair.other_user) then v_ended := now(); end if;
  insert into public.account_whatsapp_shares (owner_id, shared_with, ended_at) values (v_me, v_pair.other_user, v_ended)
  on conflict (owner_id, shared_with) do update set ended_at = excluded.ended_at;
  return true;
end;
$fn$;
revoke execute on function public.whatsapp_share_v1(text, uuid, boolean) from public, anon;
grant execute on function public.whatsapp_share_v1(text, uuid, boolean) to authenticated;

-- With whom the caller shares the own WhatsApp number, the newest first: the person, the name and since when.
create or replace function public.my_whatsapp_shares_v1()
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  perform public.mcp_require_native();
  return coalesce((select jsonb_agg(jsonb_build_object('user_id', s.shared_with,
                                                       'name', public.account_display_name(s.shared_with),
                                                       'since', s.since) order by s.since desc, s.shared_with)
                     from public.account_whatsapp_shares s where s.owner_id = auth.uid()), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.my_whatsapp_shares_v1() from public, anon;
grant execute on function public.my_whatsapp_shares_v1() to authenticated;

-- Takes the own WhatsApp number back from one person, also where the conversation with them is gone.
create or replace function public.whatsapp_share_end_v1(p_user uuid)
returns void language plpgsql security definer set search_path = public as $fn$
begin
  perform public.mcp_require_native();
  delete from public.account_whatsapp_shares where owner_id = auth.uid() and shared_with = p_user;
end;
$fn$;
revoke execute on function public.whatsapp_share_end_v1(uuid) from public, anon;
grant execute on function public.whatsapp_share_end_v1(uuid) to authenticated;

-- A person's own export names with whom they share the number and since when. It names these two columns and not the row: a mark
-- or a time of change in it would tell of a block, which is the affair of the one who blocked.
do $patch$
declare
  v_def text := pg_temp.place_replace(pg_get_functiondef('public.export_my_personal_data_v1()'::regprocedure),
    $p$\|\| jsonb_build_object\('meetings',$p$,
    $n$|| jsonb_build_object('account_whatsapp_shares', (select coalesce(jsonb_agg(jsonb_build_object(
                                                          'shared_with', s.shared_with, 'since', s.since) order by s.since, s.shared_with), '[]'::jsonb)
                                                        from public.account_whatsapp_shares s where s.owner_id = v_me))
    || jsonb_build_object('meetings',$n$);
begin
  if v_def is null then
    raise exception 'export_my_personal_data_v1: the place to change is not there once' using errcode = 'XX000';
  end if;
  execute v_def;
end $patch$;

-- Whether one of two people asked the other one for a number in the last seven days, in whichever conversation; with
-- p_only_other, whether the other one asked. The record names the conversation and never the other person; who the two are is
-- read from the conversation again. Not for callers.
create or replace function public.whatsapp_asked_lately(p_me uuid, p_other uuid, p_other_member uuid, p_only_other boolean)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (
    select 1 from public.message_events e
     where e.event = 'whatsapp_asked' and (e.actor_user_id = p_other or (not p_only_other and e.actor_user_id = p_me))
       and e.created_at > now() - make_interval(days => 7)
       and case e.detail ->> 'context_kind'
             when 'account_conversation' then exists (
               select 1 from public.account_conversations c
                where c.id = (e.detail ->> 'context_id')::uuid
                  and c.user_a = least(p_me, p_other) and c.user_b = greatest(p_me, p_other))
             else 2 = (
               select count(distinct p.member_id) from public.conversation_participants p
                 join public.members m on m.id = p.member_id
                where p.conversation_id = (e.detail ->> 'context_id')::uuid
                  and (m.user_id in (p_me, p_other) or m.id = p_other_member)) end);
$fn$;
revoke execute on function public.whatsapp_asked_lately(uuid, uuid, uuid, boolean) from public, anon, authenticated;

-- Whether a message, as message_source answers it, may go along to WhatsApp: its author did not keep it back, and no business
-- it comes from has switched the passing on of messages off. A message brought into a conversation of two people names only the
-- message it was taken from, so the way back is followed, also over several steps. Where a message on that way is gone nobody
-- can say which business it was from, and it counts as forward_message counts it: as free. Not for callers.
create or replace function public.whatsapp_may_go_along(p_src jsonb)
returns boolean language sql stable security definer set search_path = public as $fn$
  with recursive way(workspace_id, origin, step) as (
    select (p_src ->> 'workspace_id')::uuid, p_src -> 'forwarded_from', 0
    union all
    select o.workspace_id, o.forwarded_from, w.step + 1
      from way w
      cross join lateral (
        select n.workspace_id, n.forwarded_from from public.member_notes n
         where w.origin ->> 'kind' = 'member_note' and n.id = (w.origin ->> 'message_id')::uuid
        union all
        select i.workspace_id, q.forwarded_from from public.space_inquiry_messages q
          join public.space_inquiries i on i.id = q.inquiry_id
         where w.origin ->> 'kind' = 'inquiry_message' and q.id = (w.origin ->> 'message_id')::uuid
        union all
        select null::uuid, a.forwarded_from from public.account_messages a
         where w.origin ->> 'kind' = 'account_message' and a.id = (w.origin ->> 'message_id')::uuid
        union all
        select null::uuid, g.forwarded_from from public.account_group_messages g
         where w.origin ->> 'kind' = 'group_message' and g.id = (w.origin ->> 'message_id')::uuid) o
     where w.step < 20)
  select not (p_src ->> 'no_forward')::boolean and not (p_src ->> 'is_notice')::boolean
     and not exists (select 1 from way
                      where workspace_id is not null and not public.feature_effective(workspace_id, 'messageForwarding'));
$fn$;
revoke execute on function public.whatsapp_may_go_along(jsonb) from public, anon, authenticated;

-- Whether the caller can go on in WhatsApp with the other one of a conversation, and with which number: state is ready,
-- mine_missing, theirs_missing, off or not_two, and number is empty for every state but ready. Beside it, what is the caller's
-- own: mine_shared (shared with this one person), mine_open (the other one may see the own number, by that or by "Who sees
-- what") and asked (the other one asked for it in the last seven days and cannot see it yet). A block changes none of the
-- three by itself, so they do not tell of one.
-- With p_messages the answer also holds, for those of them that may go along, the words as they are now: what was locked,
-- deleted or belongs elsewhere is missing there.
create or replace function public.whatsapp_handover_v1(p_kind text, p_conversation uuid, p_messages uuid[] default null)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_pair record;
  v_mine text;
  v_theirs text;
  v_state text;
  v_shared boolean;
  v_open boolean;
  v_answer jsonb;
begin
  select * into v_pair from public.whatsapp_handover_pair(p_kind, p_conversation);
  select btrim(coalesce(p.whatsapp, '')) into v_mine from public.profiles p where p.id = auth.uid();
  -- One question for all: what the owner chose or shared, which a block answers with no. A missing number, a hidden one and a
  -- blocked person leave the same empty text here, and nothing after this line can tell them apart.
  v_theirs := coalesce((select btrim(p.whatsapp) from public.profiles p
                         where p.id = v_pair.other_user
                           and public.whatsapp_shown_to(p.id, auth.uid())), '');
  v_state := case
    when not v_pair.is_two then 'not_two'
    when v_pair.workspace_id is not null
         and not public.feature_effective(v_pair.workspace_id, 'whatsappIntegration') then 'off'
    when coalesce(v_mine, '') = '' then 'mine_missing'
    when v_theirs = '' then 'theirs_missing'
    else 'ready' end;
  v_shared := v_pair.other_user is not null and exists (
    select 1 from public.account_whatsapp_shares s where s.owner_id = auth.uid() and s.shared_with = v_pair.other_user);
  v_open := v_shared or (v_pair.other_user is not null
                         and public.account_field_reaches(auth.uid(), 'contact_channels', v_pair.other_user));
  v_answer := jsonb_build_object('state', v_state, 'number', case when v_state = 'ready' then v_theirs else '' end,
    'mine_shared', v_shared, 'mine_open', v_open,
    'asked', v_pair.other_user is not null and not v_open and v_state in ('ready', 'mine_missing', 'theirs_missing')
             and public.whatsapp_asked_lately(auth.uid(), v_pair.other_user, v_pair.other_member, true));
  if p_messages is null then return v_answer; end if;
  return v_answer || jsonb_build_object('messages', (
    select coalesce(jsonb_object_agg(x.id, x.src -> 'body'), '{}'::jsonb)
      from (select i.id, public.message_source(case p_kind when 'conversation' then 'member_note' else 'account_message' end,
                                               i.id) as src
              from (select distinct u.id from unnest(p_messages) u(id) limit 20) i) x
     where x.src ->> 'context_id' = p_conversation::text
       and public.whatsapp_may_go_along(x.src)));
end;
$fn$;
revoke execute on function public.whatsapp_handover_v1(text, uuid, uuid[]) from public, anon;
grant execute on function public.whatsapp_handover_v1(text, uuid, uuid[]) to authenticated;

-- Leaves the line "went on in WhatsApp" in a conversation; false when the caller has one there from the last ten minutes, or
-- when the conversation is still a request, which a line of the app must neither answer nor use up.
create or replace function public.whatsapp_handover_note_v1(p_kind text, p_conversation uuid)
returns boolean language plpgsql security definer set search_path = public as $fn$
declare
  v_pair record;
  v_since timestamptz := now() - make_interval(mins => 10);
  v_seen boolean := false;
  v_note uuid;
begin
  select * into v_pair from public.whatsapp_handover_pair(p_kind, p_conversation);
  if public.whatsapp_handover_v1(p_kind, p_conversation) ->> 'state' <> 'ready' then
    raise exception 'whatsapp unavailable' using errcode = 'DKN03', detail = 'whatsapp_unavailable';
  end if;
  if v_pair.request_state <> 'accepted' then return false; end if;
  -- Two taps at once are one line.
  perform pg_advisory_xact_lock(hashtextextended('whatsapp_note:' || p_conversation::text || auth.uid()::text, 0));
  if p_kind = 'conversation' then
    if exists (select 1 from public.member_notes n
                where n.conversation_id = p_conversation and n.from_member_id = v_pair.my_member
                  and n.notice ->> 'kind' = 'whatsapp' and n.created_at > v_since) then
      return false;
    end if;
    -- Whether the other one had read everything: then the line leaves it so.
    select not exists (select 1 from public.member_notes n
                        where n.conversation_id = p_conversation and n.from_member_id <> p.member_id
                          and n.created_at > coalesce(p.last_read_at, '-infinity')) into v_seen
      from public.conversation_participants p
     where p.conversation_id = p_conversation and p.member_id = v_pair.other_member;
  elsif exists (select 1 from public.account_messages m
                 where m.conversation_id = p_conversation and m.author_id = auth.uid()
                   and m.notice ->> 'kind' = 'whatsapp' and m.created_at > v_since) then
    return false;
  end if;
  v_note := public.post_context_notice(p_kind, p_conversation,
    jsonb_build_object('kind', 'whatsapp', 'actor_name', public.account_display_name(auth.uid()), 'at', now()),
    'Went on in WhatsApp');
  if p_kind = 'account_conversation' then
    update public.account_messages set read_at = now() where id = v_note;
  elsif v_seen then
    update public.conversation_participants set last_read_at = now()
     where conversation_id = p_conversation and member_id = v_pair.other_member;
  end if;
  return true;
end;
$fn$;
revoke execute on function public.whatsapp_handover_note_v1(text, uuid) from public, anon;
grant execute on function public.whatsapp_handover_note_v1(text, uuid) to authenticated;

-- Asks the other one for a number with one ordinary message, whose words the app writes in the language of the person who asks.
-- One question a week for the two, whoever asks and in whichever conversation. The same request again is the same message.
create or replace function public.whatsapp_ask_v1(p_kind text, p_conversation uuid, p_body text, p_request_id uuid)
returns uuid language plpgsql security definer set search_path = public as $fn$
declare
  v_me uuid := auth.uid();
  v_pair record;
  v_message uuid;
begin
  select * into v_pair from public.whatsapp_handover_pair(p_kind, p_conversation);
  if p_request_id is null then
    raise exception 'request id required' using errcode = 'DKN02', detail = 'request_id';
  end if;
  if length(btrim(coalesce(p_body, ''))) = 0 then
    raise exception 'empty message' using errcode = 'DKN02', detail = 'body';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('whatsapp_ask:' || least(v_me, v_pair.other_user)::text
    || greatest(v_me, v_pair.other_user)::text, 0));
  select e.message_id into v_message from public.message_events e
   where e.actor_user_id = v_me and e.event = 'whatsapp_asked'
     and e.detail ->> 'request_id' = p_request_id::text and e.detail ->> 'context_id' = p_conversation::text;
  if v_message is not null then return v_message; end if;
  if public.whatsapp_handover_v1(p_kind, p_conversation) ->> 'state' <> 'theirs_missing' then
    raise exception 'whatsapp question not needed' using errcode = 'DKN03', detail = 'whatsapp_not_needed';
  end if;
  if public.whatsapp_asked_lately(v_me, v_pair.other_user, v_pair.other_member, false) then
    raise exception 'whatsapp already asked' using errcode = 'DKN03', detail = 'whatsapp_already_asked';
  end if;
  if v_pair.request_state <> 'accepted' and v_pair.requested_by = v_me then
    raise exception 'request pending' using errcode = 'DKN03', detail = 'request_pending';
  end if;
  if p_kind = 'conversation' then
    v_message := public.send_conversation_message_v2(p_conversation, p_body, p_request_id);
  else
    v_message := (public.account_message_send_core(v_me, v_pair.other_user, p_body, p_request_id) ->> 'message_id')::uuid;
  end if;
  insert into public.message_events (message_kind, message_id, event, actor_user_id, detail)
  values (case p_kind when 'conversation' then 'member_note' else 'account_message' end, v_message, 'whatsapp_asked', v_me,
          jsonb_build_object('context_kind', p_kind, 'context_id', p_conversation, 'request_id', p_request_id));
  return v_message;
end;
$fn$;
revoke execute on function public.whatsapp_ask_v1(text, uuid, text, uuid) from public, anon;
grant execute on function public.whatsapp_ask_v1(text, uuid, text, uuid) to authenticated;

-- The line "went on in WhatsApp" is nothing to read: it counts in no unread number, also beside messages that do, and marking a
-- conversation as unread goes back to the last message and not to the line.
do $patch$
declare
  v_fn regprocedure;
  v_def text;
begin
  foreach v_fn in array array['public.my_workspace_inbox_v1(timestamptz, text)', 'public.my_inbox()',
                              'public.my_conversations(uuid, boolean)', 'public.my_conversation_flags()']::regprocedure[] loop
    v_def := pg_temp.place_replace(pg_get_functiondef(v_fn),
      $p$and\s+(n\.created_at\s*>\s*coalesce\(\s*mine\.last_read_at\s*,\s*'-infinity'\s*\))$p$,
      $n$and n.notice ->> 'kind' is distinct from 'whatsapp' and \1$n$);
    if v_def is null then
      raise exception '%: the place to change is not there once', v_fn using errcode = 'XX000';
    end if;
    execute v_def;
  end loop;
  v_def := pg_temp.place_replace(pg_get_functiondef('public.mark_conversation_unread(uuid)'::regprocedure),
    $p$and\s+(n\.from_member_id\s*<>\s*v_me\s*;)$p$, $n$and n.notice ->> 'kind' is distinct from 'whatsapp' and \1$n$);
  if v_def is null then
    raise exception 'mark_conversation_unread: the place to change is not there once' using errcode = 'XX000';
  end if;
  execute v_def;
end $patch$;

-- The push of a message in a conversation of a business. The line "went on in WhatsApp" has none: the telephone of the other
-- one rings when the message in WhatsApp arrives.
create or replace trigger member_notes_push
  after insert on public.member_notes
  for each row when (new.notice ->> 'kind' is distinct from 'whatsapp') execute function public.notify_member_note();

select public.set_deskilo_schema_version(1464);
