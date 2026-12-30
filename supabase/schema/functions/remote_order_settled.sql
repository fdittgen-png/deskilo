-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_order_settled(o business_outbox, p_outcome text, p_answer jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  r public.remote_orders;
  v_taken boolean := p_outcome in ('applied', 'duplicate', 'confirmed_already', 'declined_already');
begin
  if not v_taken and p_outcome not in ('malformed', 'unknown_method', 'other_business', 'bad_digest', 'event_conflict', 'unknown_kind', 'environment_differs', 'wrong_side',
      'not_available', 'currency_differs', 'too_many_lines', 'order_refused', 'terms_differ', 'unknown_order', 'order_differs') then
    return false;
  end if;
  if o.kind = 'order.place' and p_outcome = 'order_refused' and p_answer ->> 'reason' = 'too_many_open' then
    p_outcome := 'too_many_open_orders';
  end if;
  update public.business_outbox set state = case when v_taken then 'delivered' else 'refused' end, outcome = p_outcome, settled_at = now(), lease_token = null, lease_until = null -- real time: the way to another server
   where event_id = o.event_id;
  update public.remote_business_links set attention = nullif(attention, 'undelivered') where link_id = o.link_id and v_taken;
  select * into r from public.remote_orders x where x.workspace_id = o.workspace_id and x.link_id = o.link_id and x.order_ref = (o.body::jsonb ->> 'order_ref')::uuid for update;
  if o.kind = 'order.place' then
    if p_answer ->> 'currency' ~ '^[A-Z]{3}$' then
      update public.remote_orders x set answer = coalesce(x.answer, '{}') || jsonb_build_object('currency', p_answer ->> 'currency') where x.id = r.id;
    end if;
    if v_taken then
      update public.remote_orders set state = 'received', acted_at = public.business_now(o.workspace_id) where id = r.id and state = 'sending';
    elsif p_outcome in ('terms_differ', 'event_conflict') then
      -- the other server has an order under this name: what it holds is not known here
      perform public.remote_order_check(r.id, p_outcome);
    elsif r.state = 'withdrawing' then
      -- there is nothing to take back
      update public.business_outbox x set state = 'cancelled', settled_at = now() where x.link_id = o.link_id and x.kind = 'order.withdraw' and x.state = 'pending' -- real time: the way to another server
         and x.body::jsonb ->> 'order_ref' = r.order_ref::text;
      update public.remote_orders set state = 'withdrawn', acted_at = public.business_now(o.workspace_id) where id = r.id;
      perform public.remote_order_reopen(r.id);
    elsif r.state = 'sending' then
      perform public.remote_order_check(r.id, p_outcome);
      perform public.remote_order_reopen(r.id);
    end if;
  elsif p_outcome in ('confirmed_already', 'declined_already') then
    perform public.remote_order_answer(r.id, split_part(p_outcome, '_', 1), p_answer ->> 'fingerprint', p_answer);
  elsif o.kind = 'order.withdraw' and v_taken then
    if r.state = 'withdrawing' then
      update public.remote_orders set state = 'withdrawn', acted_at = public.business_now(o.workspace_id) where id = r.id;
      perform public.remote_order_reopen(r.id);
    elsif r.state <> 'withdrawn' then
      perform public.remote_order_check(r.id, 'answer_does_not_fit');
    end if;
  elsif not v_taken then
    perform public.remote_order_check(r.id, p_outcome);
  end if;
  return true;
end;
$function$
