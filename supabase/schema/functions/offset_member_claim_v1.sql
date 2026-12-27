-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.offset_member_claim_v1(p_workspace_id uuid, p_obligation_id uuid, p_invoice_id uuid, p_amount_cents bigint, p_revision integer, p_request_id uuid, p_note text DEFAULT ''::text)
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
  i public.invoices;
  v_match public.invoice_matches;
  v_paid bigint;
  v_due bigint;
  v_resolution text;
  v_note text := btrim(coalesce(p_note, ''));
  v_payment_ledger uuid;
  v_ledger uuid;
  v_alloc uuid;
  v_applied jsonb;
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
  v_digest := md5(v_me::text || p_obligation_id::text || p_invoice_id::text
                  || coalesce(p_amount_cents, 0)::text || coalesce(p_revision, 0)::text || v_note);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'offset', v_digest);
  if v_done is not null then return v_done; end if;

  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into o from public.purchase_obligations
   where id = p_obligation_id and workspace_id = p_workspace_id for update;
  if o.id is null then raise exception 'unknown obligation'; end if;
  if o.creditor_kind <> 'member' then raise exception 'only a member''s claim is offset'; end if;
  if o.creditor_member_id = v_me then
    -- the amount compared is the whole claim, so that a payment in parts is judged as one; an offset also settles an
    -- invoice, so only a person who holds both rights could do it instead
    v_rule := public.may_decide_own(p_workspace_id, 'recordOutgoingPayments', v_me,
      public.purchase_amount_functional(o.purchase_id, o.amount_cents, v_me), p_also => 'issueInvoices');
    if v_rule is null then
      perform public.refuse_own_decision(p_workspace_id, 'recordOutgoingPayments', v_me,
        'another person must offset your own claim', p_also => 'issueInvoices');
    end if;
  end if;
  if o.state <> 'open' then raise exception 'this claim is not open'; end if;
  if o.revision <> coalesce(p_revision, 0) then raise exception 'stale revision'; end if;
  if coalesce(p_amount_cents, 0) <= 0 then raise exception 'the amount must be positive'; end if;
  if p_amount_cents > 2147483647 then raise exception 'the amount is too large'; end if;
  if o.legacy_member_credit_id is null then
    raise exception 'the credit of this claim is not identified; review it first';
  end if;
  select * into c from public.ledger_entries where id = o.legacy_member_credit_id;
  v_applied := public.purchase_obligation_invoice(o);
  if v_applied is not null then raise exception 'this claim is already applied to an invoice'; end if;

  select * into i from public.invoices
   where id = p_invoice_id and workspace_id = p_workspace_id;
  if i.id is null or i.member_id <> o.creditor_member_id then
    raise exception 'an invoice of the same member';
  end if;
  if i.currency <> o.currency then raise exception 'an invoice in the currency of the claim'; end if;
  if i.voided_at is not null or i.total_cents <= 0 then
    raise exception 'an open invoice to settle';
  end if;
  if i.settled_by_invoice_id is not null then raise exception 'an open invoice to settle'; end if;
  select * into v_match from public.invoice_matches where invoice_id = i.id;
  v_due := public.invoice_still_due_cents(i.id);
  if v_match.invoice_id is not null and
     (v_match.status <> 'confirmed' or v_match.resolution <> 'under_accepted'
      or v_match.writeoff_at is not null) then
    raise exception 'an open invoice to settle';
  end if;
  if p_amount_cents > v_due then raise exception 'the amount exceeds what the invoice still owes'; end if;
  select coalesce(sum(a.amount_cents), 0) into v_paid
    from public.purchase_settlement_allocations a
   where a.workspace_id = o.workspace_id and a.obligation_id = o.id;
  if p_amount_cents > o.amount_cents - v_paid then
    raise exception 'the amount exceeds what remains of the claim';
  end if;
  v_resolution := case when p_amount_cents = v_due then 'exact' else 'under_accepted' end;
  if v_resolution = 'under_accepted' and v_note = '' then
    v_note := 'part offset against an expense claim';
  end if;

  -- 1. the claim falls by the offset, like a cash payment
  insert into public.ledger_entries
    (workspace_id, member_id, kind, category, amount_cents, description, period,
     occurred_on, vat_percent)
  values (o.workspace_id, o.creditor_member_id, 'charge', 'reimbursement', p_amount_cents::int,
          left('Offset against ' || i.number, 200), c.period, null, 0)
  returning id into v_ledger;
  -- 2. a registered payment of the same amount, matched to the invoice
  insert into public.ledger_entries
    (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on)
  values (o.workspace_id, o.creditor_member_id, 'credit', 'payment', p_amount_cents::int,
          left('Offset of an expense claim against ' || i.number, 200),
          to_char(public.workspace_today(o.workspace_id), 'YYYY-MM'), null)
  returning id into v_payment_ledger;
  perform public.match_invoice(i.id, v_payment_ledger, v_resolution, v_note);
  if not exists (select 1 from public.invoice_matches im
                  where im.invoice_id = i.id and im.status = 'confirmed') then
    raise exception 'a validation policy holds invoice payments; the offset is refused';
  end if;
  -- 3. the allocation, and the claim moves on
  insert into public.purchase_settlement_allocations
    (workspace_id, obligation_id, kind, amount_cents, invoice_id, ledger_entry_id,
     request_id, actor_member_id)
  values (o.workspace_id, o.id, 'offset', p_amount_cents, i.id, v_ledger, p_request_id, v_me)
  returning id into v_alloc;
  update public.purchase_obligations set revision = revision + 1 where id = o.id;
  if v_rule in ('sole', 'test_side') then
    perform public.record_sole_decision(p_workspace_id, v_me, 'claim_offset', p_amount_cents, o.currency, o.purchase_id);
  end if;

  select public.purchase_obligation_json(po) into v_result
    from public.purchase_obligations po where po.id = o.id;
  v_result := jsonb_build_object('allocation_id', v_alloc, 'invoice_id', i.id,
                                 'resolution', v_resolution, 'obligation', v_result);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'offset', v_digest, v_result);
end;
$function$
