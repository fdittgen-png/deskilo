-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_bill_link_v1(p_cash_entry_id uuid, p_payment_id uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  e public.counter_cash_entries := public.till_bill_entry(p_cash_entry_id, p_request_id);
  p public.outgoing_payments;
  v_me uuid;
  v_done jsonb;
  v_digest text;
begin
  select m.id into v_me from public.members m where m.workspace_id = e.workspace_id and m.user_id = auth.uid() and m.status = 'active';
  v_digest := md5(v_me::text || e.id::text || coalesce(p_payment_id::text, ''));
  v_done := public.purchase_request_begin(e.workspace_id, p_request_id, 'till_bill_link', v_digest);
  if v_done is not null then return v_done || '{"replayed": true}'::jsonb; end if;
  -- the row a reconciliation with the bank locks too
  perform 1 from public.outgoing_payments x where x.id = p_payment_id and x.workspace_id = e.workspace_id for update;
  select * into p from public.till_bill_hand_payments(e) x where x.id = p_payment_id;
  if p.id is null then
    perform public.refuse('DKG11', '{"field": "payment", "reason": "not_this_money"}'::jsonb,
      'only a payment of this bill in cash, of the same amount and not matched yet, can be the money of this paid-out');
  end if;
  -- the entry of the payment moves from the bank to money in transit
  if public.book_period_closed(e.workspace_id, p.reported_paid_on) then
    perform public.refuse('DKB08', jsonb_build_object('day', p.reported_paid_on, 'what', 'payment'),
      'this payment is dated inside a closed period of the books: reopen the period first');
  end if;
  insert into public.till_bill_payments (workspace_id, cash_entry_id, outgoing_payment_id, by_hand, request_id, actor_member_id)
  values (e.workspace_id, e.id, p.id, true, p_request_id, v_me);
  return public.purchase_request_end(e.workspace_id, p_request_id, 'till_bill_link', v_digest,
    jsonb_build_object('settled', true, 'amount_cents', p.amount_cents, 'left_cents', public.till_bill_left(e), 'payment_id', p.id, 'replayed', false));
end;
$function$
