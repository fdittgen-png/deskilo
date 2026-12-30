-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_order_confirm_v1(p_sales_order_id uuid, p_fingerprint text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  r public.remote_orders := public.remote_order_mine(p_sales_order_id);
  v_me uuid := (public.customer_order_actor(r.workspace_id)).id;
  v_rev public.customer_order_revisions;
  v_open jsonb;
begin
  if r.side = 'seller' and r.state = 'confirmed' and r.fingerprint = p_fingerprint then
    return public.remote_order_json(r) || '{"replayed": true}';
  end if;
  r := public.remote_order_to_answer(p_sales_order_id);
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKU07';
  elsif r.fingerprint is distinct from p_fingerprint then
    perform public.refuse('DKR21', '{"problem": "fingerprint"}', 'these are not the terms of the order');
  end if;
  select jsonb_agg(e ->> 'id' order by i) into v_open from jsonb_array_elements(r.lines) with ordinality x(e, i) where jsonb_array_length(e -> 'why') > 0 and not e ? 'choice';
  if v_open is not null then
    perform public.refuse('DKR20', jsonb_build_object('lines', v_open), 'a line of the order cannot be told exactly: choose first');
  end if;
  v_rev := public.remote_order_draft_plain(p_sales_order_id);
  if not public.remote_order_draft_same(r, v_rev) then
    perform public.refuse('DKR21', '{"problem": "draft"}', 'the draft says something else than the order as it was sent');
  end if;
  perform set_config('deskilo.remote_order', r.id::text, true);
  perform public.confirm_customer_order_v1(r.workspace_id, p_sales_order_id, v_rev.revision, v_rev.draft_version);
  perform set_config('deskilo.remote_order', '', true);
  update public.remote_orders set state = 'confirmed', request_id = p_request_id, acted_by = v_me, acted_at = public.business_now(r.workspace_id) where id = r.id returning * into r;
  perform public.business_outbox_put(r.link_id, 'order.confirmed', public.remote_order_confirmation(r));
  perform public.business_outbox_tick();
  return public.remote_order_json(r) || '{"replayed": false}';
end;
$function$
