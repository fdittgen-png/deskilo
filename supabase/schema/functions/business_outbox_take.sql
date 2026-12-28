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
begin
  perform pg_advisory_xact_lock(hashtextextended('business_outbox_take', 0));
  -- a server the operator took off the list gets nothing; its messages wait
  update public.business_outbox b set outcome = 'server_not_allowed', state = 'pending', next_attempt_at = now() + interval '1 hour'
    from public.remote_business_links k
   where k.link_id = b.link_id and k.peer_origin <> all (public.instance_linked_servers()) and b.next_attempt_at <= now()
     and (b.state = 'pending' or (b.state = 'sending' and b.lease_until < now()));
  select b.* into o from public.business_outbox b join public.remote_business_links k on k.link_id = b.link_id
   where b.next_attempt_at <= now() and (b.state = 'pending' or (b.state = 'sending' and b.lease_until < now()))
     and (p_event_id is null or b.event_id = p_event_id)
     and (b.kind like 'link.%' or k.state = 'active')
     and not exists (select 1 from public.business_outbox e
                      where e.link_id = b.link_id and e.sequence < b.sequence and e.state in ('pending', 'sending'))
     and (select count(*) from public.business_outbox s join public.remote_business_links sk on sk.link_id = s.link_id
           where s.state = 'sending' and s.lease_until >= now() and sk.peer_origin = k.peer_origin) < 2
   order by b.next_attempt_at, b.event_id limit 1 for update of b;
  if o.event_id is null then
    return null;
  end if;
  update public.business_outbox set state = 'sending', attempts = attempts + 1, lease_token = gen_random_uuid(),
         lease_until = now() + make_interval(secs => p_lease_seconds)
   where event_id = o.event_id returning * into o;
  select * into l from public.remote_business_links where link_id = o.link_id;
  select case when o.kind = 'link.claim' then public.remote_link_key(s.decrypted_secret, 'deskilo-claim-v1|' || l.link_id)
              else s.decrypted_secret end into v_key
    from vault.decrypted_secrets s where s.id = case when o.kind = 'link.claim' then l.ticket_secret_id else l.out_secret_id end;
  return jsonb_build_object('event_id', o.event_id, 'lease_token', o.lease_token, 'origin', l.peer_origin,
    'url', l.peer_origin || '/functions/v1/business-inbox', 'body', o.body,
    'headers', public.business_message_headers(case when o.kind = 'link.claim' then 'claim:' || l.link_id else l.out_key_id end,
                                               v_key, l.peer_installation_id, o.event_id, o.body));
end;
$function$
