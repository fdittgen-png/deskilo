-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_order_send_v1(p_purchase_order_id uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_order public.purchase_orders;
  l public.remote_business_links;
  r public.remote_orders;
  v_me uuid;
  v_theirs text;
  v_count integer;
begin
  select * into v_order from public.purchase_orders o where o.id = p_purchase_order_id;
  if v_order.id is null or not public.is_member_of(v_order.workspace_id) then
    raise exception 'unknown purchase order' using errcode = 'DKU04';
  end if;
  v_me := public.purchase_order_actor(v_order.workspace_id);
  perform public.interworkspace_writer(v_order.workspace_id);
  perform public.require_feature(v_order.workspace_id, 'businessesOnOtherServers');
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKU07';
  end if;
  select * into l from public.remote_business_links k where k.workspace_id = v_order.workspace_id and k.supplier_id = v_order.supplier_id
   order by k.ended_at is null desc, k.created_datetime desc limit 1 for update;
  select * into v_order from public.purchase_orders o where o.id = v_order.id for update;
  select * into r from public.remote_orders o where o.workspace_id = v_order.workspace_id and o.request_id = p_request_id;
  if r.purchase_order_id = v_order.id then
    return public.remote_order_json(r) || '{"replayed": true}';
  elsif r.id is not null then
    raise exception 'this request id was used for another order' using errcode = 'DKU07';
  end if;
  perform public.remote_order_no_other_way(v_order.id);
  if v_order.state <> 'draft' then
    perform public.refuse('DKR22', jsonb_build_object('state', v_order.state), 'only a draft purchase order is sent');
  elsif exists (select 1 from public.purchase_order_sends s where s.order_id = v_order.id and s.state in ('pending', 'unconfirmed')) then
    perform public.refuse('DKR19', '{"state": "email"}', 'an e-mail of this order may be on its way');
  elsif l.state is distinct from 'active' then
    perform public.refuse('DKR12', jsonb_build_object('state', l.state), 'the supplier has no active connection');
  elsif public.business_environment(l.workspace_id) is distinct from l.peer_environment then
    perform public.refuse('DKR09', null, 'a live business and a test business exchange nothing');
  end if;
  -- what the supplier's server said of its currency counts until the two make new keys
  select o.answer ->> 'currency' into v_theirs from public.remote_orders o
   where o.link_id = l.link_id and o.generation = l.generation and o.answer ->> 'currency' is not null order by o.created_datetime desc, o.id limit 1;
  if v_theirs <> v_order.currency then
    perform public.refuse('DKR17', jsonb_build_object('currency', v_theirs), 'the supplier takes orders in another currency');
  end if;
  select count(*) into v_count from public.purchase_order_lines x where x.order_id = v_order.id;
  if v_count not between 1 and public.remote_order_max_lines() then
    perform public.refuse('DKR18', jsonb_build_object('problem', 'lines', 'max', public.remote_order_max_lines()), 'an order between two servers has one to a hundred lines');
  end if;
  update public.purchase_orders set state = 'sent', sent_at = public.business_now(v_order.workspace_id), sent_via = 'linked', revision = revision + 1
   where id = v_order.id returning * into v_order;
  insert into public.remote_orders (workspace_id, link_id, generation, side, purchase_order_id, state, terms, request_id, acted_by)
  values (l.workspace_id, l.link_id, l.generation, 'buyer', v_order.id, 'sending', public.remote_order_terms(v_order), p_request_id, v_me) returning * into r;
  -- the text round the terms has room in the last two thousand bytes
  if octet_length(r.terms::text) > 262144 - 2000 then
    perform public.refuse('DKR18', '{"problem": "bytes"}', 'the order is too large for one message');
  end if;
  update public.remote_orders o set fingerprint = public.remote_order_fingerprint(r.terms), place_event_id = public.business_outbox_put(l.link_id, 'order.place',
           jsonb_build_object('order_ref', r.order_ref, 'fingerprint', public.remote_order_fingerprint(r.terms), 'terms', r.terms))
   where o.id = r.id returning * into r;
  update public.remote_orders o set seen_at = public.business_now(v_order.workspace_id), seen_by = v_me where o.purchase_order_id = v_order.id and o.state = 'check' and o.seen_at is null;
  perform public.business_outbox_tick();
  return public.remote_order_json(r) || '{"replayed": false}';
end;
$function$
