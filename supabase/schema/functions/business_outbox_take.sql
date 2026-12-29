-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_outbox_take(p_lease_seconds integer, p_event_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  o public.business_outbox;
  l public.remote_business_links;
  v_key text;
  v_lets text;
begin
  perform pg_advisory_xact_lock(hashtextextended('business_outbox_take', 0));
  -- a server the operator took off the list gets nothing; its messages wait
  update public.business_outbox b set outcome = 'server_not_allowed', state = 'pending', lease_token = null, lease_until = null,
         next_attempt_at = now() + make_interval(hours => 1)
   where public.business_outbox_origin(b) <> all (public.instance_linked_servers()) and b.next_attempt_at <= now() and not public.business_at_rest(b.workspace_id)
     and (b.state = 'pending' or (b.state = 'sending' and b.lease_until < now()));
  select b.* into o from public.business_outbox b join public.remote_business_links k on k.link_id = b.link_id
   where b.next_attempt_at <= now() and (b.state = 'pending' or (b.state = 'sending' and b.lease_until < now()))
     and (p_event_id is null or b.event_id = p_event_id) and public.business_outbox_may_go(b.workspace_id, b.kind)
     and (b.kind <> 'link.moved' or public.business_outbox_origin(b) = any (public.instance_linked_servers()))
     -- a business that says it is elsewhere gets no order until both agreed again: they wait here
     and (b.kind like 'link.%' or (k.state = 'active' and k.moved_to is null))
     -- a claim and an agreement go first; the rest in its order, once there are keys and the agreement has been answered
     and (b.kind in ('link.claim', 'link.agreed')
          or (k.out_secret_id is not null
              and not exists (select 1 from public.business_outbox e where e.link_id = b.link_id and e.state in ('pending', 'sending')
                                 and (e.kind = 'link.agreed' or (e.kind <> 'link.claim' and e.sequence < b.sequence and not (b.kind like 'link.%' and e.kind like 'order.%'))))))
     and (select count(*) from public.business_outbox s
           where s.state = 'sending' and s.lease_until >= now() and public.business_outbox_origin(s) = public.business_outbox_origin(b)) < 2
   -- one taken before whose answer nobody booked comes after those that wait since before its lease ran out
   order by greatest(b.next_attempt_at, b.lease_until), b.event_id limit 1 for update of b;
  if o.event_id is null then
    return null;
  end if;
  v_lets := public.business_moved_lets(array[o.workspace_id]);
  update public.business_outbox set state = 'sending', attempts = attempts + 1, lease_token = gen_random_uuid(),
         lease_until = now() + make_interval(secs => p_lease_seconds)
   where event_id = o.event_id returning * into o;
  perform set_config('deskilo.rest_lets', v_lets, true);
  select * into l from public.remote_business_links where link_id = o.link_id;
  if o.kind = 'link.claim' then
    -- only the ticket names the server that made it
    l.peer_installation_id := null;
    select public.remote_link_key(s.decrypted_secret, 'deskilo-claim-v1|' || h.link_id) into v_key
      from public.remote_link_handshakes h join vault.decrypted_secrets s on s.id = h.ticket_secret_id where h.link_id = o.link_id;
  else
    select s.decrypted_secret into v_key from vault.decrypted_secrets s where s.id = l.out_secret_id;
  end if;
  return jsonb_build_object('event_id', o.event_id, 'lease_token', o.lease_token, 'origin', public.business_outbox_origin(o),
    'url', public.business_outbox_origin(o) || '/functions/v1/business-inbox', 'body', o.body,
    'headers', public.business_message_headers(case when o.kind = 'link.claim' then 'claim:' || l.link_id else l.out_key_id end,
                                               v_key, l.peer_installation_id, o.event_id, o.body));
end;
$function$
