-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_member_reimbursement_v1(p_workspace_id uuid, p_obligation_id uuid, p_amount_cents bigint, p_revision integer, p_request_id uuid, p_paid_on date, p_method text DEFAULT 'bank_transfer'::text, p_reference text DEFAULT ''::text)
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
  c public.ledger_entries;
  v_tz text;
  v_paid bigint;
  v_payment uuid;
  v_ledger uuid;
  v_alloc uuid;
  v_result jsonb;
  v_rule text;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null then raise exception 'not an active member'; end if;
  if not public.has_permission(p_workspace_id, 'recordOutgoingPayments') then
    raise exception 'you may not record outgoing payments';
  end if;
  v_digest := md5(v_me::text || p_obligation_id::text || coalesce(p_amount_cents, 0)::text
                  || coalesce(p_revision, 0)::text || coalesce(p_paid_on::text, '')
                  || coalesce(p_method, '') || coalesce(p_reference, ''));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'reimburse', v_digest);
  if v_done is not null then return v_done; end if;

  -- The same lock the invoice issue takes: a payment and an invoice of this
  -- workspace never interleave their reads of the member account.
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into o from public.purchase_obligations
   where id = p_obligation_id and workspace_id = p_workspace_id for update;
  if o.id is null then raise exception 'unknown obligation'; end if;
  if o.creditor_kind <> 'member' then
    raise exception 'a supplier is paid once its bill can be submitted';
  end if;
  if o.creditor_member_id = v_me then
    -- the amount compared is the whole claim, so that a payment in parts is judged as one
    v_rule := public.may_decide_own(p_workspace_id, 'recordOutgoingPayments', v_me, public.purchase_amount_functional(o.purchase_id, o.amount_cents, v_me));
    if v_rule is null then
      perform public.refuse_own_decision(p_workspace_id, 'recordOutgoingPayments', v_me,
        'another person must record the payment of your own claim');
    end if;
  end if;
  if o.state <> 'open' then raise exception 'this claim is not open'; end if;
  if o.revision <> coalesce(p_revision, 0) then raise exception 'stale revision'; end if;
  if coalesce(p_amount_cents, 0) <= 0 then raise exception 'the amount must be positive'; end if;
  if coalesce(p_method, '') not in ('bank_transfer', 'cash', 'card', 'other') then
    raise exception 'unknown payment method';
  end if;
  if p_paid_on is null then raise exception 'state the date the money was paid'; end if;
  select w.timezone into v_tz from public.workspaces w where w.id = p_workspace_id;
  if p_paid_on > (public.business_now(p_workspace_id) at time zone coalesce(nullif(v_tz, ''), 'UTC'))::date then
    raise exception 'a payment dated in the future is not a payment yet';
  end if;
  if o.legacy_member_credit_id is null then
    raise exception 'the credit of this claim is not identified; review it first';
  end if;
  select * into c from public.ledger_entries where id = o.legacy_member_credit_id;
  if public.purchase_obligation_invoice(o) is not null then
    raise exception 'this claim is already applied to an invoice';
  end if;
  select coalesce(sum(a.amount_cents), 0) into v_paid
    from public.purchase_settlement_allocations a
   where a.workspace_id = o.workspace_id and a.obligation_id = o.id;
  if p_amount_cents > o.amount_cents - v_paid then
    raise exception 'the amount exceeds what remains of the claim';
  end if;
  if p_amount_cents > 2147483647 then raise exception 'the amount is too large'; end if;

  insert into public.outgoing_payments
    (workspace_id, payee_kind, payee_member_id, currency, amount_cents, method,
     reported_paid_on, reference, state, actor_member_id, request_id)
  values (o.workspace_id, 'member', o.creditor_member_id, o.currency, p_amount_cents,
          p_method, p_paid_on, left(coalesce(p_reference, ''), 200), 'reported', v_me, p_request_id)
  returning id into v_payment;
  insert into public.ledger_entries
    (workspace_id, member_id, kind, category, amount_cents, description, period,
     occurred_on, vat_percent)
  values (o.workspace_id, o.creditor_member_id, 'charge', 'reimbursement', p_amount_cents::int,
          left(coalesce(nullif(p_reference, ''), c.description), 200), c.period, p_paid_on, 0)
  returning id into v_ledger;
  insert into public.purchase_settlement_allocations
    (workspace_id, obligation_id, payment_id, kind, amount_cents, ledger_entry_id,
     request_id, actor_member_id)
  values (o.workspace_id, o.id, v_payment, 'payment', p_amount_cents, v_ledger,
          p_request_id, v_me)
  returning id into v_alloc;
  update public.purchase_obligations set revision = revision + 1 where id = o.id;
  if v_rule in ('sole', 'test_side') then
    perform public.record_sole_decision(p_workspace_id, v_me, 'claim_paid', p_amount_cents, o.currency, o.purchase_id);
  end if;

  select public.purchase_obligation_json(po) into v_result
    from public.purchase_obligations po where po.id = o.id;
  v_result := jsonb_build_object('payment_id', v_payment, 'allocation_id', v_alloc,
                                 'obligation', v_result);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'reimburse', v_digest, v_result);
end;
$function$
