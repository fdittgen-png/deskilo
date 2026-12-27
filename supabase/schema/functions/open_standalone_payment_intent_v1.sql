-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.open_standalone_payment_intent_v1(p_workspace_id uuid, p_financial_subject_id uuid, p_provider text, p_amount_cents integer, p_currency text, p_request_id uuid, p_invoice_ids uuid[])
 RETURNS TABLE(id uuid, reference text, status text, order_id text, created_at timestamp with time zone, reused boolean)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid := gen_random_uuid();
  v_ref text;
  v_ws_currency text;
  v_me public.members;
  v_old public.payment_intents;
  v_claim uuid[];
  v_due bigint;
begin
  -- #4165 -- the caller pays as the member they are, as whoever issues the invoices, or through a live billing-access
  -- grant of this subject (0910): a billing-only customer pays from their own account without becoming a member.
  select m.* into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if not public.feature_operation_allowed(p_workspace_id, 'onlinePayments', 'accept_new') then
    perform public.refuse('DKC17', jsonb_build_object('reason', 'online_payments_off'), 'online payments are off in this workspace');
  end if;
  -- a payment without a subject is nobody's own: two empty values are not the same person
  if (p_financial_subject_id is null or p_financial_subject_id is distinct from v_me.id)
     and not public.has_permission(p_workspace_id, 'issueInvoices')
     and not public.billing_grant_live(p_workspace_id, p_financial_subject_id) then
    perform public.refuse('DKC02', jsonb_build_object('reason', 'not_your_subject'),
      'a payment is opened for yourself, through a billing access, or by whoever issues the invoices');
  end if;
  select upper(currency_code) into v_ws_currency from public.workspaces w where w.id = p_workspace_id;
  if v_ws_currency is null then
    perform public.refuse('DKC17', jsonb_build_object('reason', 'workspace_unknown'), 'unknown workspace');
  end if;
  if upper(coalesce(p_currency, '')) <> v_ws_currency then
    perform public.refuse('DKC11', jsonb_build_object('currency', v_ws_currency),
      format('a payment is taken in the workspace currency (%s), not %s', v_ws_currency, p_currency));
  end if;
  if p_amount_cents is null or p_amount_cents <= 0 then
    perform public.refuse('DKC07', jsonb_build_object('reason', 'not_positive'), 'a payment intent needs a positive amount');
  end if;
  if p_request_id is null then
    perform public.refuse('DKC17', jsonb_build_object('reason', 'request_id_missing'), 'a standalone payment names its request id');
  end if;
  v_claim := array(select distinct x from unnest(coalesce(p_invoice_ids, array[]::uuid[])) x where x is not null order by 1);

  -- The same lock and lookup as open_payment_intent: one request id names one payment, whichever adapter opened it.
  perform pg_advisory_xact_lock(hashtextextended('payment_request:' || p_workspace_id::text || ':' || p_request_id::text, 0));
  select * into v_old from public.payment_intents i
    where i.workspace_id = p_workspace_id and i.request_id = p_request_id;
  if found then
    if v_old.allocation_mode <> 'explicit' or v_old.member_id <> p_financial_subject_id
       or v_old.provider <> p_provider or v_old.amount_cents <> p_amount_cents
       or upper(v_old.currency) <> v_ws_currency
       or v_old.claimed_invoice_ids is distinct from v_claim then
      perform public.refuse('DKC15', '{}'::jsonb, 'payment request conflict: this request id was opened with another payment');
    end if;
    if v_old.claim_withdrawn_at is not null then
      raise exception 'the invoices of this payment were withdrawn: a new payment names them again'
        using errcode = 'DKC12';
    end if;
    return query select v_old.id, v_old.reference, v_old.status, v_old.order_id, v_old.created_at, true;
    return;
  end if;

  -- The #3671 lock order: the subject's invoices by id, before the check.
  perform 1 from public.invoices i
   where i.id = any (v_claim) and i.workspace_id = p_workspace_id and public.member_pays_for(p_financial_subject_id, i.member_id)
   order by i.id for update;
  perform public.check_standalone_payment_claim(p_workspace_id, p_financial_subject_id, v_claim, v_ws_currency);
  select sum(public.invoice_still_due_cents(x)) into v_due from unnest(v_claim) x;
  if p_amount_cents <> v_due then
    raise exception 'a payment of these invoices is what they still owe (% in minor units), not %', v_due, p_amount_cents
      using errcode = 'DKC07';
  end if;

  v_ref := public.next_document_number(p_workspace_id, 'payment');
  insert into public.payment_intents (id, workspace_id, member_id, provider, order_id, period, amount_cents, currency,
                                      reference, request_id, claimed_invoice_ids, allocation_mode)
  values (v_id, p_workspace_id, p_financial_subject_id, p_provider, 'pending:' || v_id::text,
          to_char(public.workspace_today(p_workspace_id), 'YYYY-MM'), p_amount_cents, v_ws_currency,
          v_ref, p_request_id, v_claim, 'explicit');
  return query select i.id, i.reference, i.status, i.order_id, i.created_at, false
    from public.payment_intents i where i.id = v_id;
end;
$function$
