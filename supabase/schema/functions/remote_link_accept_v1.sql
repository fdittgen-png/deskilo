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
  v_event uuid;
begin
  if p_request_id is null then
    raise exception 'an agreement names its request id' using errcode = 'DKU07';
  end if;
  select * into l from public.remote_business_links where workspace_id = p_workspace_id and request_id = p_request_id;
  if l.link_id is not null then
    return jsonb_build_object('link_id', l.link_id, 'state', l.state, 'replayed', true,
      'event_id', (select o.event_id from public.business_outbox o where o.link_id = l.link_id and o.kind = 'link.claim'));
  end if;
  select * into t from public.remote_link_text_read(p_workspace_id, p_link_text);
  perform public.remote_link_party_free(p_workspace_id, p_side, p_party_id);
  -- an attempt the other server refused left no keys: the same invitation may be tried again
  delete from public.remote_business_links where link_id = t.link_id and workspace_id = p_workspace_id and state = 'ended' and in_secret_id is null;
  if exists (select 1 from public.remote_business_links where link_id = t.link_id) then
    perform public.refuse('DKR07', '{"reason": "used"}', 'this invitation was used');
  end if;
  insert into public.trade_businesses (workspace_id) values (p_workspace_id) on conflict do nothing;
  insert into public.remote_business_links (link_id, workspace_id, inviting, side, supplier_id, member_id, state, request_id, peer_origin,
                                            own_nonce, ticket_secret_id, agreed_by, agreed_at)
  values (t.link_id, p_workspace_id, false, p_side, case p_side when 'buyer' then p_party_id end, case p_side when 'seller' then p_party_id end,
          'waiting_them', p_request_id, t.origin, encode(extensions.gen_random_bytes(32), 'hex'), public.remote_link_secret_put(t.ticket), v_me, now())
  returning * into l;
  v_event := public.business_outbox_put(l.link_id, 'link.claim',
    jsonb_build_object('nonce', l.own_nonce, 'side', p_side, 'card', public.remote_link_card(p_workspace_id)));
  return jsonb_build_object('link_id', l.link_id, 'event_id', v_event, 'state', l.state, 'replayed', false);
end;
$function$
