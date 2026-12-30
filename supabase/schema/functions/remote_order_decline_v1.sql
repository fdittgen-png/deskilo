-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_order_decline_v1(p_sales_order_id uuid, p_reason text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  r public.remote_orders;
  v_me uuid;
begin
  -- the draft of a declined order is gone, so a repeat is found by its request
  select * into r from public.remote_orders o where o.request_id = p_request_id and o.side = 'seller' and o.state = 'declined' and public.is_member_of(o.workspace_id);
  if r.id is not null then
    perform public.customer_order_actor(r.workspace_id);
    return public.remote_order_json(r) || '{"replayed": true}';
  end if;
  r := public.remote_order_to_answer(p_sales_order_id);
  v_me := (public.customer_order_actor(r.workspace_id)).id;
  if p_request_id is null or length(btrim(coalesce(p_reason, ''))) not between 1 and 300 then
    raise exception 'an order is declined with a request id and a reason' using errcode = 'DKU07';
  end if;
  update public.remote_orders set state = 'declined', answer = jsonb_build_object('reason', btrim(p_reason)), request_id = p_request_id, acted_by = v_me, acted_at = public.business_now(r.workspace_id)
   where id = r.id;
  perform public.remote_order_draft_goes(r.id);
  select * into r from public.remote_orders o where o.id = r.id;
  perform public.business_outbox_put(r.link_id, 'order.declined', jsonb_build_object('order_ref', r.order_ref, 'fingerprint', r.fingerprint, 'reason', btrim(p_reason)));
  perform public.business_outbox_tick();
  return public.remote_order_json(r) || '{"replayed": false}';
end;
$function$
