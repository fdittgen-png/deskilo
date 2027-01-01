-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.apply_supplier_credit_note_v1(p_workspace_id uuid, p_credit_id uuid, p_revision integer, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  d public.purchase_documents;
  b public.purchase_documents;
  o public.purchase_obligations;
  v_amount bigint;
  v_paid bigint;
  v_settles bigint;
  v_noted bigint;
  v_alloc uuid;
  v_owed uuid;
  v_ended boolean := false;
  v_agrees boolean;
  v_expected bigint;
  v_result jsonb;
  v_rule text;
  v_left bigint;
begin
  if auth.uid() is null then perform public.refuse('DKN01', null, 'not signed in'); end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null then perform public.refuse('DKN01', null, 'not an active member'); end if;
  if not public.feature_effective(p_workspace_id, 'purchases') then
    perform public.refuse('DKN01', null, 'purchases are switched off in this space');
  end if;
  if not public.has_permission(p_workspace_id, 'approveExpenses') then
    perform public.refuse('DKN01', null, 'you may not decide purchases');
  end if;
  v_digest := md5(v_me::text || p_credit_id::text || coalesce(p_revision, 0)::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'apply_credit', v_digest);
  if v_done is not null then return v_done; end if;

  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into d from public.purchase_documents
   where id = p_credit_id and workspace_id = p_workspace_id for update;
  if d.id is null then perform public.refuse('DKG11', '{"field": "purchase", "reason": "unknown"}'::jsonb, 'unknown purchase'); end if;
  if d.kind <> 'credit_note' then perform public.refuse('DKG11', '{"field": "kind", "reason": "not_a_credit_note"}'::jsonb, 'only a credit note is applied to a bill'); end if;
  if d.state <> 'draft' then raise exception 'this credit note is already decided' using errcode = 'DKD01'; end if;
  if d.revision <> coalesce(p_revision, 0) then
    raise exception 'stale revision' using errcode = 'DK409', detail = jsonb_build_object('revision', d.revision)::text;
  end if;
  if d.submitter_member_id = v_me then
    select coalesce(sum(l.gross_cents), 0)::bigint into v_amount from public.purchase_lines l where l.purchase_id = d.id;
    v_rule := public.may_decide_own(p_workspace_id, 'approveExpenses', v_me, public.purchase_amount_functional(d.id, v_amount, v_me));
    if v_rule is null then
      perform public.refuse_own_decision(p_workspace_id, 'approveExpenses', v_me,
        'another person must apply a credit note you captured');
    end if;
  end if;
  if d.original_document_id is null then perform public.refuse('DKG11', '{"field": "original_document_id", "reason": "missing"}'::jsonb, 'name the bill this credit note reverses'); end if;
  if d.supplier_id is null then perform public.refuse('DKG11', '{"field": "supplier_id", "reason": "missing"}'::jsonb, 'a credit note needs its supplier'); end if;

  select * into b from public.purchase_documents
   where id = d.original_document_id and workspace_id = p_workspace_id;
  if b.id is null or b.kind <> 'bill' or b.state <> 'approved' then
    perform public.refuse('DKD01', null, 'the bill must be approved first');
  end if;
  if b.supplier_id is distinct from d.supplier_id then
    perform public.refuse('DKG11', '{"field": "supplier_id", "reason": "not_the_bills"}'::jsonb, 'the credit note and its bill have the same supplier');
  end if;
  if b.currency <> d.currency then perform public.refuse('DKG11', '{"field": "currency", "reason": "not_the_bills"}'::jsonb, 'the credit note is in the currency of its bill'); end if;
  select * into o from public.purchase_obligations
   where purchase_id = b.id and workspace_id = p_workspace_id and creditor_kind = 'supplier'
   for update;
  if o.id is null then perform public.refuse('DKG11', '{"field": "original_document_id", "reason": "no_payable"}'::jsonb, 'the bill has no payable'); end if;
  if o.state not in ('open', 'held') then perform public.refuse('DKD01', jsonb_build_object('state', o.state), 'this payable is not open'); end if;

  select coalesce(sum(gross_cents), 0) into v_amount
    from public.purchase_lines where purchase_id = d.id;
  if v_amount <= 0 then perform public.refuse('DKG11', '{"field": "lines", "reason": "missing"}'::jsonb, 'a credit note needs an amount'); end if;
  perform public.purchase_check_rates(d.id);
  select coalesce(sum(a.amount_cents), 0) into v_paid
    from public.purchase_settlement_allocations a
   where a.workspace_id = o.workspace_id and a.obligation_id = o.id;
  select coalesce(sum(l.gross_cents), 0) into v_noted
    from public.purchase_documents n join public.purchase_lines l on l.purchase_id = n.id
   where n.workspace_id = p_workspace_id and n.original_document_id = b.id and n.kind = 'credit_note' and n.state = 'approved';
  if v_noted + v_amount > o.amount_cents then
    perform public.refuse('DKG11', jsonb_build_object('field', 'lines', 'reason', 'too_much', 'left_cents', o.amount_cents - v_noted),
      'the credit note is larger than its bill, with the notes before it');
  end if;
  -- a price is credited at most for what is left of the goods the line names: their item, or their words where they have none
  select min(g.billed - g.noted) into v_left
    -- a line by the piece is asked too where the price of its goods was credited before: the pieces are no longer worth what was billed
    from (select distinct l.service_id, case when l.service_id is null then lower(btrim(l.description)) end as words
            from public.purchase_lines l where l.purchase_id = d.id
             and (l.price_only or exists (
               select 1 from public.purchase_documents c join public.purchase_lines y on y.purchase_id = c.id and y.price_only
                where c.workspace_id = p_workspace_id and c.original_document_id = b.id and c.kind = 'credit_note' and c.state = 'approved'
                  and y.service_id is not distinct from l.service_id
                  and (l.service_id is not null or lower(btrim(y.description)) = lower(btrim(l.description)))))) k
   cross join lateral (
     select coalesce(sum(x.gross_cents) filter (where n.id = b.id), 0) as billed,
            coalesce(sum(x.gross_cents) filter (where n.id not in (b.id, d.id)), 0) as noted,
            coalesce(sum(x.gross_cents) filter (where n.id = d.id), 0) as asked
       from public.purchase_documents n join public.purchase_lines x on x.purchase_id = n.id
      where n.workspace_id = p_workspace_id
        and (n.id in (b.id, d.id) or n.original_document_id = b.id and n.kind = 'credit_note' and n.state = 'approved')
        and x.service_id is not distinct from k.service_id
        and (k.words is null or lower(btrim(x.description)) = k.words)) g
   where g.noted + g.asked > g.billed;
  if v_left is not null then
    perform public.refuse('DKG11', jsonb_build_object('field', 'lines', 'reason', 'too_much', 'left_cents', greatest(v_left, 0)),
      'the credit is larger than what is left of the line it corrects');
  end if;
  -- up to what remains it settles the bill; the supplier owes the rest
  v_settles := least(v_amount, greatest(o.amount_cents - v_paid, 0));

  update public.purchase_documents
     set state = 'approved', decided_by_member_id = v_me, decided_at = public.business_now(p_workspace_id),
         submitted_by_member_id = d.submitter_member_id,
         supplier_snapshot = b.supplier_snapshot, recipient_snapshot = b.recipient_snapshot
   where id = d.id;
  if v_settles > 0 then
    insert into public.purchase_settlement_allocations
      (workspace_id, obligation_id, kind, amount_cents, credit_document_id,
       request_id, actor_member_id)
    values (o.workspace_id, o.id, 'credit', v_settles, d.id, p_request_id, v_me)
    returning id into v_alloc;
  end if;
  if v_amount > v_settles then
    insert into public.purchase_supplier_credits (workspace_id, supplier_id, credit_document_id, currency, amount_cents)
    values (o.workspace_id, d.supplier_id, d.id, d.currency, v_amount - v_settles)
    returning id into v_owed;
  end if;
  if o.state = 'held' and o.hold_reason = 'variance' then
    -- No second person is asked here: nobody releases the hold, the comparison ends it, and a bill that agrees like this
    -- would never have been held. Who applied the note was checked above. The release fields stay empty; the event names
    -- the note. One comparison of an order's bills at a time, as when a bill is approved.
    perform 1 from public.purchase_orders where id = b.purchase_order_id and workspace_id = p_workspace_id for update;
    select x.agrees, x.expected_cents into v_agrees, v_expected from public.purchase_variance(b.id) x;
    v_ended := coalesce(v_agrees, false);
    update public.purchase_obligations
       set hold_expected_cents = coalesce(v_expected, hold_expected_cents),
           state = case when v_ended then 'open' else state end
     where id = o.id;
  end if;
  update public.purchase_obligations set revision = revision + 1 where id = o.id;
  if v_ended then
    perform public.record_applied_event(p_workspace_id, 'purchase_hold_ended', v_me, v_me,
      jsonb_build_object('purchase_id', b.id, 'reference', b.original_reference, 'credit_id', d.id,
        'credit_reference', d.original_reference, 'amount_cents', v_amount, 'currency', d.currency));
  end if;
  if v_rule in ('sole', 'test_side') then
    perform public.record_sole_decision(p_workspace_id, v_me, 'credit_applied', v_amount, d.currency, d.id);
  end if;

  select public.purchase_obligation_json(po) into v_result
    from public.purchase_obligations po where po.id = o.id;
  v_result := jsonb_build_object('allocation_id', v_alloc, 'purchase_id', d.id,
                                 'state', 'approved', 'obligation', v_result, 'hold_ended', v_ended,
                                 'supplier_credit_id', v_owed, 'credit', public.purchase_credit_note_json(d.id));
  return public.purchase_request_end(p_workspace_id, p_request_id, 'apply_credit', v_digest, v_result);
end;
$function$
