-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_order_withdraw_v1(p_purchase_order_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  r public.remote_orders := public.remote_order_mine(p_purchase_order_id);
  v_me uuid := public.purchase_order_actor(r.workspace_id);
begin
  if r.state in ('withdrawing', 'withdrawn') then
    return public.remote_order_json(r) || '{"replayed": true}';
  elsif r.state not in ('sending', 'received') then
    perform public.refuse('DKR22', jsonb_build_object('state', r.state), 'this order cannot be taken back any more');
  end if;
  update public.business_outbox set state = 'cancelled', settled_at = now() -- real time: the way to another server
   where event_id = r.place_event_id and state = 'pending' and attempts = 0;
  if found then
    update public.remote_orders set state = 'withdrawn', acted_by = v_me, acted_at = public.business_now(r.workspace_id) where id = r.id returning * into r;
    perform public.remote_order_reopen(r.id);
  else
    update public.remote_orders set state = 'withdrawing', acted_by = v_me, acted_at = public.business_now(r.workspace_id) where id = r.id returning * into r;
    perform public.business_outbox_put(r.link_id, 'order.withdraw', jsonb_build_object('order_ref', r.order_ref));
    perform public.business_outbox_tick();
  end if;
  return public.remote_order_json(r) || '{"replayed": false}';
end;
$function$
