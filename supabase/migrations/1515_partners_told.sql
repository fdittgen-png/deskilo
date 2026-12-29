-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (new columns, new keys in three answers and new functions; an app of the last release reads none of them)
--
-- The partners of a business that moved. After the release the old server tells each business on another server, once and with the keys
-- of that link, where the business is now. The other side keeps it as a sentence beside the link: the address, the keys and the state of
-- the link stay as they are, and orders wait until both agreed to new keys. So whoever sends such a message moves nothing by it.
--
-- A business that rests writes and sends nothing; this one message passes, and only once the business was let go. The keys of a link go
-- when its message arrived, at the latest after the days a message is tried (instance.link_tell_after_days).

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;
create or replace function pg_temp.patch(p_function text, p_pairs text[]) returns void language plpgsql as $fn$
declare
  v text := pg_get_functiondef(p_function::regprocedure);
begin
  for i in 1 .. array_length(p_pairs, 1) loop
    v := pg_temp.anchor_replace(v, p_pairs[i][1], p_pairs[i][2]);
    if v is null then raise exception '%: anchor % is not there exactly once', p_function, i using errcode = 'DK409'; end if;
  end loop;
  execute v;
end
$fn$;

-- ── 1. the sentence beside the link ─────────────────────────────────────────────────────────────────────────────────
alter table public.remote_business_links
  add column moved_to text check (moved_to is null or public.server_origin_valid(moved_to)),
  add column moved_said_at timestamptz,
  add constraint remote_business_links_moved check ((moved_to is null) = (moved_said_at is null));
-- audience: no signed-in person, as for the whole table; remote_links_v1 tells who may see it
revoke select (moved_to, moved_said_at) on public.remote_business_links from public, anon, authenticated;
comment on column public.remote_business_links.moved_to is
  'Where the other business says it is now. Text for a person: nothing is ever sent there before both agreed to new keys.';
comment on column public.remote_business_links.moved_said_at is 'When the other business said so; gone when both agreed again.';

-- Keeps what the old server of the other business answered to a message: where that business is now. Anything but the address of
-- another server is passed over, and so is a link that is not agreed or has ended.
create function public.remote_link_moved(p_link_id uuid, p_address text)
returns void language sql security definer set search_path = '' as $fn$
  update public.remote_business_links set moved_to = p_address, moved_said_at = now()
   where link_id = p_link_id and active_at is not null and ended_at is null
     and public.server_origin_valid(p_address) and p_address <> peer_origin and p_address is distinct from moved_to
$fn$;
revoke execute on function public.remote_link_moved(uuid, text) from public, anon, authenticated, service_role;
comment on function public.remote_link_moved(uuid, text) is 'Keeps beside a link where the other business says it is now; changes neither address, keys nor state.';

-- Whether a link both agreed to has no keys here: it came with a move, or its keys went when its business had left and came back.
create function public.remote_link_needs_invitation(l public.remote_business_links)
returns boolean language sql stable security definer set search_path = '' as $fn$
  select l.active_at is not null and l.ended_at is null and l.out_secret_id is null and not public.business_moved_away(l.workspace_id)
$fn$;
revoke execute on function public.remote_link_needs_invitation(public.remote_business_links) from public, anon, authenticated, service_role;
comment on function public.remote_link_needs_invitation(public.remote_business_links) is 'Whether both sides have to agree to a link again, by a new invitation, before anything is sent over it.';

select pg_temp.patch('public.remote_link_told(uuid, jsonb)', array[
  [$a$'link.agreed', 'link.paused', 'link.resumed')$a$, $a$'link.agreed', 'link.paused', 'link.resumed', 'link.moved')$a$],
  [$a$    return '{"outcome": "superseded"}';
  end if;$a$,
  $a$    return '{"outcome": "superseded"}';
  elsif v_kind = 'link.moved' and (public.server_origin_valid(p_body ->> 'address') and p_body ->> 'address' <> l.peer_origin) is not true then
    return '{"outcome": "malformed"}';
  end if;$a$],
  [$a$they_paused_at = case v_kind when 'link.paused' then now() when 'link.resumed' then null else they_paused_at end$a$,
  $a$they_paused_at = case v_kind when 'link.paused' then now() when 'link.resumed' then null else they_paused_at end,
         -- a business that pauses or goes on with these keys is at home again
         moved_to = case v_kind when 'link.moved' then p_body ->> 'address' end, moved_said_at = case v_kind when 'link.moved' then now() end$a$]]);
select pg_temp.patch('public.remote_link_adopt(uuid)', array[
  [$a$keys_since = clock_timestamp(),$a$, $a$keys_since = clock_timestamp(), moved_to = null, moved_said_at = null,$a$]]);
-- without anything to look at nobody agrees to anything: a link that came with a move has no other side yet
select pg_temp.patch('public.remote_link_agree_v1(uuid, text)', array[
  [$a$if p_seen is distinct from$a$, $a$if p_seen is null or p_seen is distinct from$a$]]);
select pg_temp.patch('public.remote_links_v1(uuid)', array[
  [$a$'attention_at', l.attention_at,$a$,
  $a$'attention_at', l.attention_at, 'moved_to', l.moved_to, 'moved_said_at', l.moved_said_at,
              'needs_invitation', public.remote_link_needs_invitation(l),$a$]]);
select pg_temp.patch('public.my_waiting_v1()', array[
  [$a$(values (l.attention is not null and l.ended_at is null, l.attention_at),$a$,
  $a$(values (l.attention is not null and l.ended_at is null and l.moved_to is null, l.attention_at),
                                         -- until this side has opened the new invitation
                                         (l.moved_to is not null and l.ended_at is null and h.link_id is null and not exists (
                                            select 1 from public.remote_link_handshakes n where n.link_id = l.link_id and not n.inviting), l.moved_said_at),
                                         -- until the invitation is made
                                         (public.remote_link_needs_invitation(l) and h.link_id is null and public.is_admin_of(l.workspace_id) and not exists (
                                            select 1 from public.remote_link_invitations i where i.link_id = l.link_id and i.used_at is null and i.revoked_at is null
                                               and i.expires_at > now()), l.created_datetime),$a$],
  [$a$(l.state = 'waiting_us' and public.is_admin_of(l.workspace_id)$a$, $a$(l.state = 'waiting_us' and l.active_at is null and public.is_admin_of(l.workspace_id)$a$]]);

-- an order that waits for this says so on its own page
select pg_temp.patch('public.remote_order_json(public.remote_orders)', array[
  [$a$'link_state', l.state,$a$, $a$'link_state', l.state, 'moved_to', l.moved_to,$a$]]);

-- ── 2. the old server tells ─────────────────────────────────────────────────────────────────────────────────────────
-- Whether a message of this business may leave now. While it rests nothing does, but for the news that it has moved.
create function public.business_outbox_may_go(p_workspace_id uuid, p_kind text)
returns boolean language sql stable security definer set search_path = '' as $fn$
  select not public.business_at_rest(p_workspace_id) or (p_kind = 'link.moved' and public.business_moved_away(p_workspace_id))
$fn$;
revoke execute on function public.business_outbox_may_go(uuid, text) from public, anon, authenticated, service_role;
comment on function public.business_outbox_may_go(uuid, text) is 'Whether a message to a business on another server may leave: at rest only the news of a move.';

-- Lets the rows of [p_rooms] be written although the business has left, for the messages of this file alone; answers what stood there
-- before, to be put back.
create function public.business_moved_lets(p_rooms uuid[])
returns text language plpgsql security definer set search_path = '' as $fn$
declare
  v_before text := coalesce(current_setting('deskilo.rest_lets', true), '');
begin
  perform set_config('deskilo.rest_lets', array_to_string(array(select r from unnest(p_rooms) r where public.business_moved_away(r)), ','), true);
  return v_before;
end
$fn$;
revoke execute on function public.business_moved_lets(uuid[]) from public, anon, authenticated, service_role;
comment on function public.business_moved_lets(uuid[]) is 'Opens the guard of the rest for the messages that tell of a move; answers the setting before, to be put back.';

-- Writes the message of each link both sides agreed to. A link without keys cannot be told: its owner tells that partner.
create function public.business_moved_tell(p_rooms uuid[], p_address text)
returns void language plpgsql security definer set search_path = '' as $fn$
declare
  v_lets text := public.business_moved_lets(p_rooms);
begin
  perform public.business_outbox_put(l.link_id, 'link.moved', jsonb_build_object('address', p_address))
     from public.remote_business_links l
    where l.workspace_id = any (p_rooms) and l.active_at is not null and l.ended_at is null and l.out_secret_id is not null;
  perform set_config('deskilo.rest_lets', v_lets, true);
end
$fn$;
revoke execute on function public.business_moved_tell(uuid[], text) from public, anon, authenticated, service_role;
comment on function public.business_moved_tell(uuid[], text) is 'Queues, for each link of a business that was let go, the one message that says where it is now.';
select pg_temp.patch('public.business_move_let_go(text, jsonb)', array[
  [$a$  perform public.business_moved_push(v.id);$a$,
  $a$  perform public.business_moved_push(v.id);
  perform public.business_moved_tell(v_rooms, v.to_address);$a$]]);

-- What a message to a business that is no longer here is answered: its address, to whoever holds the keys of the link.
create function public.business_moved_answer(p_workspace_id uuid)
returns jsonb language sql stable security definer set search_path = '' as $fn$
  select coalesce((select jsonb_build_object('outcome', 'moved', 'answer', jsonb_build_object('address', d.to_address))
                     from public.business_departures d
                    where public.business_moved_away(p_workspace_id) and d.business_id = any (public.business_rest_rooms(p_workspace_id))
                      and d.released_at is not null and d.ended_at is null), '{"outcome": "at_rest"}')
$fn$;
revoke execute on function public.business_moved_answer(uuid) from public, anon, authenticated, service_role;
comment on function public.business_moved_answer(uuid) is 'The answer to a signed message while a business rests: "moved" with the address once it was let go, else "at rest".';
select pg_temp.patch('public.business_inbox_accept(text, text, jsonb, text)', array[
  [$a$    return '{"outcome": "at_rest"}';$a$,
  $a$    return public.business_moved_answer((select l.workspace_id from public.remote_business_links l where l.link_id = v_link));$a$]]);

select pg_temp.patch('public.business_outbox_tick()', array[
  [$a$not public.business_at_rest(o.workspace_id)$a$, $a$public.business_outbox_may_go(o.workspace_id, o.kind)$a$]]);
select pg_temp.patch('public.business_outbox_take(integer, uuid)', array[
  [$a$  v_key text;
begin$a$, $a$  v_key text;
  v_lets text;
begin$a$],
  [$a$(p_event_id is null or b.event_id = p_event_id) and not public.business_at_rest(b.workspace_id)
     and (b.kind like 'link.%' or k.state = 'active')$a$,
  $a$(p_event_id is null or b.event_id = p_event_id) and public.business_outbox_may_go(b.workspace_id, b.kind)
     and (b.kind <> 'link.moved' or public.business_outbox_origin(b) = any (public.instance_linked_servers()))
     -- a business that says it is elsewhere gets no order until both agreed again: they wait here
     and (b.kind like 'link.%' or (k.state = 'active' and k.moved_to is null))$a$],
  [$a$  update public.business_outbox set state = 'sending',$a$,
  $a$  v_lets := public.business_moved_lets(array[o.workspace_id]);
  update public.business_outbox set state = 'sending',$a$],
  [$a$  select * into l from public.remote_business_links where link_id = o.link_id;$a$,
  $a$  perform set_config('deskilo.rest_lets', v_lets, true);
  select * into l from public.remote_business_links where link_id = o.link_id;$a$]]);

-- Lets the keys of [p_links] go, with what was begun for the next ones; the trigger of the tables takes them out of Vault.
create function public.remote_link_keys_go(p_links uuid[])
returns void language sql security definer set search_path = '' as $fn$
  update public.remote_link_invitations set ticket_secret_id = null where link_id = any (p_links) and ticket_secret_id is not null;
  delete from public.remote_link_handshakes where link_id = any (p_links);
  update public.remote_business_links set out_secret_id = null, in_secret_id = null
   where link_id = any (p_links) and coalesce(out_secret_id, in_secret_id) is not null;
$fn$;
revoke execute on function public.remote_link_keys_go(uuid[]) from public, anon, authenticated, service_role;
comment on function public.remote_link_keys_go(uuid[]) is 'Takes the keys of links off this server for good, once the business has moved.';

-- Books what the partner answered to the news [o]. It touches the message and the keys only; the link itself is no longer this server's.
create function public.business_moved_settled(o public.business_outbox, p_outcome text)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  v_lets text := public.business_moved_lets(array[o.workspace_id]);
  v_state text := case
    when p_outcome in ('applied', 'duplicate', 'superseded') then 'delivered'
    -- a server that does not know this message yet, or will never take it: the owner tells that partner
    when p_outcome in ('malformed', 'unknown_method', 'bad_digest', 'event_conflict', 'unknown_kind', 'link_ended') then 'refused'
    else 'pending' end;
begin
  update public.business_outbox set state = v_state, outcome = p_outcome, lease_token = null, lease_until = null,
         settled_at = case when v_state <> 'pending' then now() end,
         next_attempt_at = case when v_state = 'pending' then now() + public.business_outbox_pause(attempts) else next_attempt_at end
   where event_id = o.event_id;
  if v_state = 'delivered' then perform public.remote_link_keys_go(array[o.link_id]); end if;
  perform set_config('deskilo.rest_lets', v_lets, true);
  return jsonb_build_object('state', v_state, 'outcome', p_outcome);
end
$fn$;
revoke execute on function public.business_moved_settled(public.business_outbox, text) from public, anon, authenticated, service_role;
comment on function public.business_moved_settled(public.business_outbox, text) is 'Books the answer to the news of a move; when it arrived, the keys of that link go.';
select pg_temp.patch('public.business_outbox_settle(uuid, uuid, jsonb)', array[
  [$a$    return jsonb_build_object('state', 'lease_lost');
  end if;$a$,
  $a$    return jsonb_build_object('state', 'lease_lost');
  end if;
  if o.kind = 'link.moved' then
    return public.business_moved_settled(o, v_outcome);
  elsif v_outcome = 'moved' and public.business_outbox_origin(o) = l.peer_origin then
    -- only the address both agreed on speaks of the link. A claim goes to the server of an invitation: whatever that one answers,
    -- the message waits as with a server that rests
    perform public.remote_link_moved(l.link_id, v_answer ->> 'address');
  end if;$a$]]);

-- Every night: after the days a message is tried, the keys of a business that moved go, and what was not told is not tried again.
create function public.business_moved_keys_go()
returns void language plpgsql security definer set search_path = '' as $fn$
declare
  d record;
  v_lets text;
begin
  for d in select public.business_rest_rooms(x.business_id) as rooms from public.business_departures x
            where x.ended_at is null and public.business_moved_away(x.business_id)
              and x.released_at < now() - make_interval(days => (public.setting_value(null, 'instance.link_tell_after_days') #>> '{}')::integer)
  loop
    v_lets := public.business_moved_lets(d.rooms);
    update public.business_outbox set state = 'cancelled', settled_at = now(), lease_token = null, lease_until = null
     where workspace_id = any (d.rooms) and kind = 'link.moved' and state in ('pending', 'sending');
    perform public.remote_link_keys_go(array(select l.link_id from public.remote_business_links l where l.workspace_id = any (d.rooms)));
    perform set_config('deskilo.rest_lets', v_lets, true);
  end loop;
end
$fn$;
revoke execute on function public.business_moved_keys_go() from public, anon, authenticated, service_role;
comment on function public.business_moved_keys_go() is 'Part of the nightly purge: a business that moved keeps no key of a link longer than a message is tried.';
select pg_temp.patch('public.remote_link_secrets_purge()', array[
  [$a$  update public.remote_link_invitations set$a$,
  $a$  select public.business_moved_keys_go();
  update public.remote_link_invitations set$a$]]);

-- Handed back: what was not told is not told any more, and each partner whose keys are still here hears that the link goes on as it was.
create function public.business_moved_is_back(p_rooms uuid[])
returns void language plpgsql security definer set search_path = '' as $fn$
begin
  update public.business_outbox set state = 'cancelled', settled_at = now(), lease_token = null, lease_until = null
   where workspace_id = any (p_rooms) and kind = 'link.moved' and state in ('pending', 'sending');
  perform public.business_outbox_put(l.link_id, case when l.we_paused_at is null then 'link.resumed' else 'link.paused' end)
     from public.remote_business_links l
    where l.workspace_id = any (p_rooms) and l.active_at is not null and l.ended_at is null and l.out_secret_id is not null;
end
$fn$;
revoke execute on function public.business_moved_is_back(uuid[]) from public, anon, authenticated, service_role;
comment on function public.business_moved_is_back(uuid[]) is 'After a hand-back: stops the news of the move and takes it back with the partners that can still be told.';
select pg_temp.patch('public.business_move_wake(text, uuid, uuid, text)', array[
  [$a$  delete from public.business_move_codes where departure_id = v.id;$a$,
  $a$  perform public.business_moved_is_back(v_rooms);
  delete from public.business_move_codes where departure_id = v.id;$a$]]);

-- ── 3. what the owner reads ─────────────────────────────────────────────────────────────────────────────────────────
-- a link without keys is not connected, whatever its state says; the server a business left counts what it had
select pg_temp.patch('public.business_connections_here(uuid[])', array[
  [$a$l.state in ('active', 'paused_us', 'paused_them')$a$,
  $a$l.state in ('active', 'paused_us', 'paused_them') and (l.out_secret_id is not null or public.business_moved_away(v))$a$]]);

-- The partners of a business that moved, on either server. The one it left knows whom it told; the new one knows who agreed again.
create function public.business_partners_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_rooms uuid[] := array(select w.id from public.workspaces w
                           where w.id = p_workspace_id or w.pair_id = (select x.pair_id from public.workspaces x where x.id = p_workspace_id));
  v_main uuid := public.business_rest_main_room(v_rooms);
  v_left boolean := public.business_moved_away(p_workspace_id);
begin
  -- the owner of the live room, as business_move_owner_require asks, but without the second factor: nothing is changed and no secret is
  -- shown, and the app on the new server reads this from the old one over a session that was not raised again
  if public.mcp_is_delegated() or not exists (select 1 from public.members m where m.workspace_id = v_main and m.user_id = auth.uid()
                                                                               and m.is_owner and m.status = 'active') then
    raise exception 'only the owner reads who was told' using errcode = 'DKN01';
  end if;
  return jsonb_build_object('left', v_left,
    'from_server', (select m.from_server from public.business_moves m where m.workspace_id = any (v_rooms) order by m.moved_at desc limit 1),
    'partners', coalesce((
      select jsonb_agg(jsonb_build_object('link_id', l.link_id, 'side', l.side, 'party_id', coalesce(l.supplier_id, l.member_id),
               'name', l.peer_name, 'server', l.peer_origin,
               'state', case when not v_left then case when l.out_secret_id is null then 'waits' else 'agreed' end
                             when o.state = 'delivered' then 'told' when o.state in ('pending', 'sending') then 'on_its_way' else 'not_reached' end,
               'told_at', case when v_left and o.state = 'delivered' then o.settled_at end) order by l.peer_name, l.link_id)
        from public.remote_business_links l
        left join lateral (select b.state, b.settled_at from public.business_outbox b where b.link_id = l.link_id and b.kind = 'link.moved'
                            order by b.sequence desc limit 1) o on true
       where l.workspace_id = any (v_rooms) and l.active_at is not null and l.ended_at is null
         and (v_left or l.out_secret_id is null or exists (select 1 from public.business_moves m where m.workspace_id = l.workspace_id))), '[]'));
end
$fn$;
revoke execute on function public.business_partners_v1(uuid) from public, anon;
grant execute on function public.business_partners_v1(uuid) to authenticated;
comment on function public.business_partners_v1(uuid) is
  'For the owner: each partner on another server and whether it was told of the move (old server) or has agreed again (new server).';

select public.set_deskilo_schema_version(1515);
