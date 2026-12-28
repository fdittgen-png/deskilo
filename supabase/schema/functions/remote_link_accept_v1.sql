-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_link_accept_v1(p_workspace_id uuid, p_link_text text, p_side text, p_party_id uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.remote_link_actor(p_workspace_id, p_side, true);
  t record;
  l public.remote_business_links;
begin
  if p_request_id is null then
    raise exception 'an agreement names its request id' using errcode = 'DKU07';
  end if;
  select k.* into l from public.remote_business_links k left join public.remote_link_handshakes h using (link_id)
   where k.workspace_id = p_workspace_id and p_request_id in (k.request_id, h.request_id);
  if l.link_id is not null then
    return jsonb_build_object('link_id', l.link_id, 'state', l.state, 'replayed', true,
      'event_id', (select o.event_id from public.business_outbox o where o.link_id = l.link_id and o.kind = 'link.claim'
                    order by o.sequence desc limit 1));
  end if;
  select * into t from public.remote_link_text_read(p_workspace_id, p_link_text);
  -- the id is what the writer of the text put there: one that another business of this server has is refused like a used one
  if exists (select 1 from public.remote_link_invitations where link_id = t.link_id and workspace_id <> p_workspace_id)
     or exists (select 1 from public.remote_business_links where link_id = t.link_id and workspace_id <> p_workspace_id) then
    perform public.refuse('DKR07', '{"reason": "used"}', 'this invitation was used');
  end if;
  select * into l from public.remote_business_links where link_id = t.link_id and workspace_id = p_workspace_id for update;
  if l.active_at is not null and l.state <> 'ended' then
    if p_side <> l.side or p_party_id is distinct from coalesce(l.supplier_id, l.member_id) then
      perform public.refuse('DKR11', null, 'this link belongs to another supplier or customer');
    end if;
    update public.remote_link_invitations set revoked_at = now(), ticket_secret_id = null
     where link_id = t.link_id and workspace_id = p_workspace_id and used_at is null and revoked_at is null;
    update public.business_outbox set state = 'cancelled', settled_at = now(), lease_token = null, lease_until = null
     where link_id = t.link_id and workspace_id = p_workspace_id and kind = 'link.claim' and state in ('pending', 'sending');
    delete from public.remote_link_handshakes where link_id = t.link_id and workspace_id = p_workspace_id;
    return public.remote_link_claim_put(p_workspace_id, t.link_id, t.origin, t.ticket, p_request_id);
  end if;
  perform public.remote_link_party_free(p_workspace_id, p_side, p_party_id);
  -- an attempt the other server refused left no keys: the same invitation may be tried again
  delete from public.remote_business_links where link_id = t.link_id and workspace_id = p_workspace_id and state = 'ended' and in_secret_id is null;
  insert into public.trade_businesses (workspace_id) values (p_workspace_id) on conflict do nothing;
  insert into public.remote_business_links (link_id, workspace_id, inviting, side, supplier_id, member_id, state, request_id, peer_origin,
                                            agreed_by, agreed_at)
  values (t.link_id, p_workspace_id, false, p_side, case p_side when 'buyer' then p_party_id end, case p_side when 'seller' then p_party_id end,
          'waiting_them', p_request_id, t.origin, v_me, now())
  on conflict (link_id) do nothing;
  if not found then
    perform public.refuse('DKR07', '{"reason": "used"}', 'this invitation was used');
  end if;
  return public.remote_link_claim_put(p_workspace_id, t.link_id, t.origin, t.ticket, p_request_id);
end;
$function$
