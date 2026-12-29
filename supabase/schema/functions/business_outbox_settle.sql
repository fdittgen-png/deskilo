-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_outbox_settle(p_event_id uuid, p_lease_token uuid, p_result jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  o public.business_outbox;
  l public.remote_business_links;
  v_outcome text := left(coalesce(nullif(p_result ->> 'outcome', ''), 'no_answer'), 60);
  v_answer jsonb := p_result -> 'answer';
  h public.remote_link_handshakes;
  v_ticket text;
begin
  select k.* into l from public.remote_business_links k join public.business_outbox b on b.link_id = k.link_id where b.event_id = p_event_id for update of k;
  select * into o from public.business_outbox where event_id = p_event_id for update;
  if o.event_id is null or o.state <> 'sending' or o.lease_token is distinct from p_lease_token then
    return jsonb_build_object('state', 'lease_lost');
  end if;
  if o.kind = 'link.moved' then
    return public.business_moved_settled(o, v_outcome);
  elsif v_outcome = 'moved' and public.business_outbox_origin(o) = l.peer_origin then
    -- only the address both agreed on speaks of the link. A claim goes to the server of an invitation: whatever that one answers,
    -- the message waits as with a server that rests
    perform public.remote_link_moved(l.link_id, v_answer ->> 'address');
  end if;
  if o.kind = 'link.claim' and v_outcome in ('applied', 'duplicate') then
    -- the answer is the other half of the handshake: who it is, its random number and the generation of the keys
    select * into h from public.remote_link_handshakes where link_id = l.link_id and claim_event_id = o.event_id;
    if h.link_id is null or coalesce(v_answer ->> 'nonce', '') !~ '^[0-9a-f]{64}$' or v_answer #>> '{card,origin}' is distinct from h.peer_origin
       or coalesce(v_answer ->> 'generation', '') !~ '^[1-9][0-9]{0,8}$'
       or (l.active_at is not null and (v_answer ->> 'generation')::integer <= l.generation) then
      v_outcome := 'malformed';
    elsif v_answer #>> '{card,trade_business_id}' is distinct from coalesce(l.peer_trade_business_id::text, v_answer #>> '{card,trade_business_id}') then
      v_outcome := 'other_business';
    else
      v_outcome := coalesce(public.remote_link_card_problem(l.workspace_id, v_answer -> 'card', true), v_outcome);
    end if;
    if v_outcome in ('applied', 'duplicate') then
      select s.decrypted_secret into v_ticket from vault.decrypted_secrets s where s.id = h.ticket_secret_id;
      update public.remote_link_handshakes set generation = (v_answer ->> 'generation')::integer, peer_card = v_answer -> 'card'
       where link_id = l.link_id;
      perform public.remote_link_keys_put(l.link_id, v_ticket, v_answer ->> 'nonce');
      update public.remote_link_handshakes set ticket_secret_id = null where link_id = l.link_id;
      if l.active_at is null then
        perform public.remote_link_adopt(l.link_id);
      end if;
    end if;
  end if;
  if o.kind like 'order.%' and public.remote_order_settled(o, v_outcome, v_answer) then
    null;
  elsif v_outcome in ('applied', 'duplicate', 'superseded') then
    update public.business_outbox set state = 'delivered', outcome = v_outcome, settled_at = now(), lease_token = null, lease_until = null where event_id = o.event_id;
    update public.remote_business_links
       set active_at = case when o.kind = 'link.agreed' then coalesce(active_at, now()) else active_at end,
           out_secret_id = case when o.kind = 'link.ended' then null else out_secret_id end,
           attention = nullif(attention, 'undelivered')
     where link_id = l.link_id;
    if o.kind = 'link.agreed' then
      delete from public.remote_link_handshakes where link_id = l.link_id and inviting and generation = l.generation;
    end if;
  elsif v_outcome in ('malformed', 'unknown_method', 'other_business', 'bad_digest', 'event_conflict', 'link_ended', 'unknown_kind', 'invitation_used', 'invitation_expired',
                      'same_business', 'environment_differs', 'party_linked', 'wrong_side', 'not_available')
        or (o.kind = 'link.claim' and v_outcome in ('unauthorized', 'server_not_allowed')) then
    update public.business_outbox set state = 'refused', outcome = v_outcome, settled_at = now(), lease_token = null, lease_until = null where event_id = o.event_id;
    if o.kind = 'link.claim' and l.active_at is not null and l.state <> 'ended' then
      -- no new keys: the link goes on with those it has
      delete from public.remote_link_handshakes where link_id = l.link_id and claim_event_id = o.event_id;
    elsif o.kind = 'link.claim' or (v_outcome = 'link_ended' and l.state <> 'ended') then
      perform public.remote_link_end(l.link_id, false);
    end if;
    if o.kind <> 'link.ended' then
      perform public.remote_link_attention(l.link_id, v_outcome);
    end if;
  else
    update public.business_outbox set state = 'pending', outcome = v_outcome, lease_token = null, lease_until = null,
           next_attempt_at = now() + public.business_outbox_pause(attempts)
     where event_id = o.event_id;
    if o.created_datetime < now() - make_interval(days => (public.setting_value(null, 'instance.link_tell_after_days') #>> '{}')::integer) then
      -- nobody waits for the end of a link to arrive: after that time it is given up
      if o.kind = 'link.ended' then
        update public.business_outbox set state = 'cancelled', settled_at = now() where event_id = o.event_id;
      end if;
      perform public.remote_link_attention(l.link_id, 'undelivered');
    end if;
  end if;
  return (select jsonb_build_object('state', b.state, 'outcome', b.outcome, 'link', k.state) from public.business_outbox b
            join public.remote_business_links k on k.link_id = b.link_id where b.event_id = p_event_id);
end;
$function$
