-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_fee_statement_link_invoice_v1(p_workspace_id uuid, p_statement_id uuid, p_purchase_id uuid, p_request_id uuid, p_accept_difference_minor bigint DEFAULT NULL::bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.session_fee_actor(p_workspace_id);
  v_digest text := md5(concat_ws('|', v_me, p_statement_id, p_purchase_id, coalesce(p_accept_difference_minor::text, '-')));
  v_done jsonb;
  t public.session_fee_statements;
  i public.purchase_documents;
  d public.purchase_documents;
  o public.purchase_obligations;
  v_gross bigint;
  v_difference bigint;
  v_credited bigint := 0;
  v_paid bigint := 0;
  v_gives_way boolean;
  v_rule text;
  v_withdrawal uuid;
begin
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'fee_invoice', v_digest);
  if v_done is not null then return v_done; end if;
  perform public.session_fee_lock(p_workspace_id);
  t := public.session_fee_statement_hold(p_workspace_id, p_statement_id);
  perform 1 from public.purchase_documents x where x.workspace_id = p_workspace_id and x.id in (p_purchase_id, t.document_id) order by x.id for update;
  select * into i from public.purchase_documents x where x.workspace_id = p_workspace_id and x.id = p_purchase_id;
  if i.id is null or i.kind <> 'bill' or (i.id = t.document_id and t.document_origin = 'generated') then
    perform public.refuse('DKO18', '{"reason": "invoice_unknown"}'::jsonb, 'no such supplier invoice of this business');
  end if;
  if t.invoice_id = i.id then
    return public.purchase_request_end(p_workspace_id, p_request_id, 'fee_invoice', v_digest, public.session_fee_answer(t.id, 'done'));
  end if;
  if i.supplier_id is distinct from t.supplier_id then
    perform public.refuse('DKO18', '{"reason": "invoice_other_supplier"}'::jsonb, 'the invoice is of another supplier');
  end if;
  if i.state in ('rejected', 'cancelled') then
    perform public.refuse('DKO18', '{"reason": "invoice_not_live"}'::jsonb, 'this invoice was rejected or withdrawn');
  end if;
  if exists (select 1 from public.session_fee_statements x where i.id in (x.document_id, x.invoice_id)) then
    perform public.refuse('DKO18', '{"reason": "invoice_linked"}'::jsonb, 'this invoice belongs to another statement');
  end if;
  if i.currency <> t.currency then
    perform public.refuse('DKO18', '{"reason": "invoice_currency"}'::jsonb, 'the invoice is in another currency than the statement');
  end if;
  if i.payer_kind <> 'unpaid' then
    perform public.refuse('DKO18', '{"reason": "invoice_paid"}'::jsonb, 'this bill was recorded as paid by somebody: it is not owed to the supplier');
  end if;
  v_gross := (public.session_fee_bill(i.id) ->> 'gross_minor')::bigint;
  if v_gross <= 0 then
    perform public.refuse('DKO18', '{"reason": "amount"}'::jsonb, 'the invoice has no amount yet');
  end if;
  select * into d from public.purchase_documents x where x.id = t.document_id;
  if d.state = 'approved' then
    if t.document_origin = 'invoice' then
      perform public.refuse('DKO18', '{"reason": "document_approved"}'::jsonb, 'an approved invoice already is the bill of this statement');
    end if;
    select * into o from public.purchase_obligations x where x.purchase_id = d.id and x.creditor_kind = 'supplier' for update;
    select coalesce(sum(a.amount_cents) filter (where a.kind = 'credit'), 0), coalesce(sum(a.amount_cents) filter (where a.kind <> 'credit'), 0)
      into v_credited, v_paid from public.purchase_settlement_allocations a where a.obligation_id = o.id;
  end if;
  -- a bill the app wrote that nobody paid or credited is withdrawn below, whatever the invoice states
  v_gives_way := coalesce(o.state in ('open', 'held') and v_credited = 0 and v_paid = 0, false);
  -- withdrawing it undoes a decision: it asks what applying a credit note asks, and before anything is written
  if v_gives_way then
    if not public.has_permission(p_workspace_id, 'approveExpenses') then
      perform public.refuse('DKO18', '{"reason": "withdrawal_right"}'::jsonb,
        'the approved bill is withdrawn by somebody who may approve expenses');
    end if;
    -- one's own as in the decision on a bill: captured or submitted
    if i.submitter_member_id = v_me or i.submitted_by_member_id = v_me then
      v_rule := public.may_decide_own(p_workspace_id, 'approveExpenses', v_me, public.purchase_amount_functional(d.id, o.amount_cents, v_me));
      if v_rule is null then
        perform public.refuse_own_decision(p_workspace_id, 'approveExpenses', v_me,
          'another person must withdraw the bill for an invoice you captured');
      end if;
    end if;
  end if;
  if o.id is not null and not v_gives_way and (v_credited < o.amount_cents or v_paid <> 0) then
    -- the generated bill stays the one that is owed
    if i.state = 'approved' then
      perform public.refuse('DKO18', '{"reason": "two_payables"}'::jsonb,
        'both bills are approved: a credit note of the supplier gives one of them back first');
    end if;
    if exists (select 1 from public.purchase_lines l where l.purchase_id = i.id and l.tax_cents > 0 and coalesce(l.recoverable_tax_cents, 1) > 0) then
      perform public.refuse('DKO18', '{"reason": "approved_without_tax"}'::jsonb,
        'the approved bill states no input tax: a credit note of the supplier gives it back first, then the invoice takes its place');
    end if;
    if v_gross <> o.amount_cents - v_credited then
      perform public.refuse('DKO18', jsonb_build_object('reason', 'approved_other_amount', 'owed_minor', o.amount_cents - v_credited, 'invoice_minor', v_gross),
        'the approved bill keeps its amount: a credit note of the supplier takes back what is too much, a further bill adds what is missing');
    end if;
    update public.purchase_documents x set state = 'cancelled' where x.id = i.id;
    insert into public.purchase_sources (workspace_id, purchase_id, source_kind, source_id, role, original_reference, linked_by)
    values (p_workspace_id, d.id, 'manual', i.id, 'evidence', i.original_reference, v_me);
    update public.session_fee_statements x
       set invoice_id = i.id, accepted_difference_minor = nullif(v_gross - public.session_fee_total(t.id), 0), revision = x.revision + 1
     where x.id = t.id;
  else
    v_difference := v_gross - public.session_fee_total(t.id);
    if v_difference <> 0 and v_difference is distinct from p_accept_difference_minor then
      return public.session_fee_answer(t.id, 'difference')
             || jsonb_build_object('invoice', public.session_fee_bill(i.id), 'difference_minor', v_difference);
    end if;
    if v_gives_way then
      v_withdrawal := public.purchase_bill_withdraw(d.id, i.id, v_me, p_request_id);
      if v_rule in ('sole', 'test_side') then
        perform public.record_sole_decision(p_workspace_id, v_me, 'bill_withdrawn', o.amount_cents, o.currency, v_withdrawal);
      end if;
    end if;
    if t.document_origin = 'generated' and d.state in ('draft', 'pending') then
      update public.purchase_documents x set state = 'cancelled' where x.id = d.id;
    end if;
    update public.session_fee_statements x
       set document_id = i.id, document_origin = 'invoice', invoice_id = i.id, accepted_difference_minor = nullif(v_difference, 0),
           revision = x.revision + 1
     where x.id = t.id;
  end if;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'fee_invoice', v_digest, public.session_fee_answer(t.id, 'done'));
end;
$function$
