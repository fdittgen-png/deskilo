-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_back_supplier_credit_note_v1(p_workspace_id uuid, p_credit_id uuid, p_revision integer, p_reason text, p_request_id uuid)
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
  c public.purchase_supplier_credits;
  a public.purchase_settlement_allocations;
  v_amount bigint;
  v_day date;
  v_rule text;
  v_result jsonb;
begin
  v_me := public.command_actor(p_workspace_id, 'approveExpenses', 'purchases',
    'taking back a credit note is not available', 'purchases are switched off in this space');
  if p_request_id is null then
    perform public.refuse('DKG11', '{"field": "request", "reason": "missing"}'::jsonb, 'taking back a credit note has its request id');
  end if;
  if btrim(coalesce(p_reason, '')) = '' then
    perform public.refuse('DKG11', '{"field": "reason", "reason": "missing"}'::jsonb, 'state why the credit note is taken back');
  end if;
  v_digest := md5(v_me::text || p_credit_id::text || coalesce(p_revision, 0)::text || btrim(p_reason));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'take_back_credit', v_digest);
  if v_done is not null then return v_done; end if;

  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into d from public.purchase_documents where id = p_credit_id and workspace_id = p_workspace_id for update;
  if d.id is null then perform public.refuse('DKG11', '{"field": "purchase", "reason": "unknown"}'::jsonb, 'unknown purchase'); end if;
  if d.kind <> 'credit_note' then
    perform public.refuse('DKG11', '{"field": "kind", "reason": "not_a_credit_note"}'::jsonb, 'only a credit note is taken back');
  end if;
  -- the withdrawal of a bill that an invoice replaced stands with that invoice
  if d.state <> 'approved' or d.gives_way_to is not null then
    perform public.refuse('DKD01', jsonb_build_object('state', d.state), 'this credit note is not applied');
  end if;
  if d.revision <> coalesce(p_revision, 0) then
    raise exception 'stale revision' using errcode = 'DK409', detail = jsonb_build_object('revision', d.revision)::text;
  end if;
  select coalesce(sum(l.gross_cents), 0)::bigint into v_amount from public.purchase_lines l where l.purchase_id = d.id;
  if d.submitter_member_id = v_me then
    v_rule := public.may_decide_own(p_workspace_id, 'approveExpenses', v_me, public.purchase_amount_functional(d.id, v_amount, v_me));
    if v_rule is null then
      perform public.refuse_own_decision(p_workspace_id, 'approveExpenses', v_me,
        'another person must take back a credit note you captured');
    end if;
  end if;
  select public.purchase_day(d, coalesce(nullif(w.timezone, ''), 'UTC')) into v_day from public.workspaces w where w.id = p_workspace_id;
  if public.book_period_closed(p_workspace_id, v_day) then
    perform public.refuse('DKB08', jsonb_build_object('day', v_day, 'what', 'credit_note'), 'the day of the credit note lies in a closed period');
  end if;
  select * into b from public.purchase_documents where id = d.original_document_id and workspace_id = p_workspace_id;
  select * into o from public.purchase_obligations
   where purchase_id = b.id and workspace_id = p_workspace_id and creditor_kind = 'supplier' for update;
  select * into c from public.purchase_supplier_credits where credit_document_id = d.id and workspace_id = p_workspace_id for update;
  if c.id is not null and public.purchase_supplier_credit_left(c.id) <> c.amount_cents then
    perform public.refuse('DKG11', jsonb_build_object('field', 'credit', 'reason', 'used'), 'a part of what the supplier owes from it was used or paid back');
  end if;

  perform set_config('deskilo.purchase_take_back', d.id::text, true);
  update public.purchase_documents
     set state = 'cancelled', decided_by_member_id = v_me, decided_at = public.business_now(p_workspace_id), decision_reason = left(btrim(p_reason), 300)
   where id = d.id;
  perform set_config('deskilo.purchase_take_back', '', true);
  select * into a from public.purchase_settlement_allocations x
   where x.workspace_id = p_workspace_id and x.credit_document_id = d.id and x.kind = 'credit' and x.supplier_credit_id is null
     and not exists (select 1 from public.purchase_settlement_allocations r where r.original_allocation_id = x.id);
  if a.id is not null then
    insert into public.purchase_settlement_allocations
      (workspace_id, obligation_id, kind, amount_cents, original_allocation_id, credit_document_id, reason, request_id, actor_member_id)
    values (a.workspace_id, a.obligation_id, 'reversal', -a.amount_cents, a.id, d.id, left(btrim(p_reason), 300), p_request_id, v_me);
  end if;
  update public.purchase_obligations set revision = revision + 1 where id = o.id;
  -- a bill waits again where the comparison had ended its hold; one that a person released stays released
  if o.state = 'open' and o.hold_reason = 'variance' and o.released_at is null then
    perform public.purchase_variance_hold(o.id);
  end if;
  if b.purchase_order_id is not null then
    perform public.stock_order_vat_follow(b.purchase_order_id, public.workspace_today(p_workspace_id));
  end if;
  if v_rule in ('sole', 'test_side') then
    perform public.record_sole_decision(p_workspace_id, v_me, 'credit_taken_back', v_amount, d.currency, d.id);
  end if;

  select jsonb_build_object('purchase_id', d.id, 'state', 'cancelled', 'obligation', public.purchase_obligation_json(po)) into v_result
    from public.purchase_obligations po where po.id = o.id;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'take_back_credit', v_digest, v_result);
end;
$function$
