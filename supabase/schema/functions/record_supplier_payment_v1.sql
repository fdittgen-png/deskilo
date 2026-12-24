-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_supplier_payment_v1(p_workspace_id uuid, p_obligation_id uuid, p_amount_cents bigint, p_revision integer, p_request_id uuid, p_paid_on date, p_method text DEFAULT 'bank_transfer'::text, p_reference text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  o public.purchase_obligations;
  v_tz text;
  v_paid bigint;
  v_payment uuid;
  v_alloc uuid;
  v_result jsonb;
  v_rule text;
begin
  if auth.uid() is null then raise exception 'not signed in' using errcode = 'DKN01'; end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null then raise exception 'not an active member' using errcode = 'DKN01'; end if;
  if not public.has_permission(p_workspace_id, 'recordOutgoingPayments') then
    raise exception 'you may not record outgoing payments' using errcode = 'DKN01';
  end if;
  v_digest := md5(v_me::text || p_obligation_id::text || coalesce(p_amount_cents, 0)::text
                  || coalesce(p_revision, 0)::text || coalesce(p_paid_on::text, '')
                  || coalesce(p_method, '') || coalesce(p_reference, ''));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'pay_supplier', v_digest);
  if v_done is not null then return v_done; end if;

  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into o from public.purchase_obligations
   where id = p_obligation_id and workspace_id = p_workspace_id for update;
  if o.id is null then
    perform public.refuse('DKG11', '{"field": "obligation", "reason": "unknown"}'::jsonb, 'unknown obligation');
  end if;
  if o.creditor_kind <> 'supplier' then
    perform public.refuse('DKG11', '{"field": "obligation", "reason": "not_a_supplier"}'::jsonb, 'a member is reimbursed through the claim');
  end if;
  -- #4968: nothing is paid on a payable held for a variance until it is released
  if o.state = 'held' then
    perform public.refuse('DKX10', jsonb_build_object('obligation_id', o.id, 'hold_reason', o.hold_reason),
      'this payable is held until a person who approves expenses releases it');
  end if;
  if o.state <> 'open' then
    perform public.refuse('DKD01', jsonb_build_object('state', o.state), 'this payable is not open');
  end if;
  if coalesce((public.setting_value(p_workspace_id, 'purchase.payment_checker_from_units') #>> '{}')::bigint, 0) > 0
     and o.amount_cents >= (public.setting_value(p_workspace_id, 'purchase.payment_checker_from_units') #>> '{}')::bigint * power(10, public.currency_minor_digits((select w.currency_code from public.workspaces w where w.id = p_workspace_id)))::bigint
     and exists (select 1 from public.purchase_documents pd
                  where pd.id = o.purchase_id and pd.decided_by_member_id = v_me) then
    -- the business's own rule: the amount somebody may approve alone does not lift it, being the only one who can does
    v_rule := public.may_decide_own(p_workspace_id, 'recordOutgoingPayments', v_me);
    if v_rule is null then
      perform public.refuse_own_decision(p_workspace_id, 'recordOutgoingPayments', v_me,
        'another person than the approver records the payments of a payable this size', p_limit_counts => false);
    end if;
  end if;
  if o.revision <> coalesce(p_revision, 0) then
    raise exception 'stale revision' using errcode = 'DK409', detail = jsonb_build_object('revision', o.revision)::text;
  end if;
  if coalesce(p_amount_cents, 0) <= 0 then
    perform public.refuse('DKG11', '{"field": "amount", "reason": "not_positive"}'::jsonb, 'the amount must be positive');
  end if;
  if coalesce(p_method, '') not in ('bank_transfer', 'cash', 'card', 'other') then
    perform public.refuse('DKG11', '{"field": "method", "reason": "unknown"}'::jsonb, 'unknown payment method');
  end if;
  if p_paid_on is null then
    perform public.refuse('DKG11', '{"field": "paid_on", "reason": "missing"}'::jsonb, 'state the date the money was paid');
  end if;
  select w.timezone into v_tz from public.workspaces w where w.id = p_workspace_id;
  if p_paid_on > (now() at time zone coalesce(nullif(v_tz, ''), 'UTC'))::date then
    perform public.refuse('DKG11', '{"field": "paid_on", "reason": "future"}'::jsonb, 'a payment dated in the future is not a payment yet');
  end if;
  select coalesce(sum(a.amount_cents), 0) into v_paid
    from public.purchase_settlement_allocations a
   where a.workspace_id = o.workspace_id and a.obligation_id = o.id;
  if p_amount_cents > o.amount_cents - v_paid then
    perform public.refuse('DKG11', jsonb_build_object('field', 'amount', 'reason', 'above_remaining', 'remaining_cents', o.amount_cents - v_paid), 'the amount exceeds what remains of the payable');
  end if;
  if p_amount_cents > 2147483647 then
    perform public.refuse('DKG11', '{"field": "amount", "reason": "too_large"}'::jsonb, 'the amount is too large');
  end if;

  insert into public.outgoing_payments
    (workspace_id, payee_kind, payee_supplier_id, currency, amount_cents, method,
     reported_paid_on, reference, state, actor_member_id, request_id)
  values (o.workspace_id, 'supplier', o.creditor_supplier_id, o.currency, p_amount_cents,
          p_method, p_paid_on, left(coalesce(p_reference, ''), 200), 'reported', v_me, p_request_id)
  returning id into v_payment;
  insert into public.purchase_settlement_allocations
    (workspace_id, obligation_id, payment_id, kind, amount_cents, request_id, actor_member_id)
  values (o.workspace_id, o.id, v_payment, 'payment', p_amount_cents, p_request_id, v_me)
  returning id into v_alloc;
  update public.purchase_obligations set revision = revision + 1 where id = o.id;
  if v_rule in ('sole', 'test_side') then
    perform public.record_sole_decision(p_workspace_id, v_me, 'bill_paid', p_amount_cents, o.currency, o.purchase_id);
  end if;

  select public.purchase_obligation_json(po) into v_result
    from public.purchase_obligations po where po.id = o.id;
  v_result := jsonb_build_object('payment_id', v_payment, 'allocation_id', v_alloc,
                                 'obligation', v_result);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'pay_supplier', v_digest, v_result);
end;
$function$
