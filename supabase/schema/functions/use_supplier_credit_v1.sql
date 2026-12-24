-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.use_supplier_credit_v1(p_workspace_id uuid, p_credit_id uuid, p_obligation_id uuid, p_revision integer, p_amount_cents bigint, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  c public.purchase_supplier_credits;
  o public.purchase_obligations;
  v_units bigint;
  v_most bigint;
  v_alloc uuid;
  v_result jsonb;
  v_rule text;
begin
  v_me := public.command_actor(p_workspace_id, 'recordOutgoingPayments', 'purchases',
    'using a supplier''s credit is not available', 'using a supplier''s credit is not available');
  v_digest := md5(v_me::text || p_credit_id::text || p_obligation_id::text || coalesce(p_revision, 0)::text || coalesce(p_amount_cents, 0)::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'use_credit', v_digest);
  if v_done is not null then return v_done; end if;

  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into c from public.purchase_supplier_credits where id = p_credit_id and workspace_id = p_workspace_id for update;
  if c.id is null then
    perform public.refuse('DKG11', '{"field": "credit", "reason": "unknown"}'::jsonb, 'unknown supplier credit');
  end if;
  select * into o from public.purchase_obligations where id = p_obligation_id and workspace_id = p_workspace_id for update;
  if o.id is null then
    perform public.refuse('DKG11', '{"field": "obligation", "reason": "unknown"}'::jsonb, 'unknown obligation');
  end if;
  if o.creditor_supplier_id is distinct from c.supplier_id then
    perform public.refuse('DKG11', '{"field": "obligation", "reason": "another_supplier"}'::jsonb, 'the credit is used for a bill of the same supplier');
  end if;
  if o.currency <> c.currency then
    perform public.refuse('DKG11', '{"field": "currency", "reason": "not_the_credits"}'::jsonb, 'the credit is used for a bill in its currency');
  end if;
  if o.state = 'held' then
    perform public.refuse('DKX10', jsonb_build_object('obligation_id', o.id, 'hold_reason', o.hold_reason),
      'this payable is held until a person who approves expenses releases it');
  end if;
  if o.state <> 'open' then
    perform public.refuse('DKD01', jsonb_build_object('state', o.state), 'this payable is not open');
  end if;
  v_units := coalesce((public.setting_value(p_workspace_id, 'purchase.payment_checker_from_units') #>> '{}')::bigint, 0);
  if v_units > 0
     and o.amount_cents >= v_units * power(10, public.currency_minor_digits((select w.currency_code from public.workspaces w where w.id = p_workspace_id)))::bigint
     and exists (select 1 from public.purchase_documents pd where pd.id = o.purchase_id and pd.decided_by_member_id = v_me) then
    v_rule := public.may_decide_own(p_workspace_id, 'recordOutgoingPayments', v_me);
    if v_rule is null then
      perform public.refuse_own_decision(p_workspace_id, 'recordOutgoingPayments', v_me,
        'another person than the approver settles a payable this size', p_limit_counts => false);
    end if;
  end if;
  if o.revision <> coalesce(p_revision, 0) then
    raise exception 'stale revision' using errcode = 'DK409', detail = jsonb_build_object('revision', o.revision)::text;
  end if;
  if coalesce(p_amount_cents, 0) <= 0 then
    perform public.refuse('DKG11', '{"field": "amount", "reason": "not_positive"}'::jsonb, 'the amount must be positive');
  end if;
  v_most := public.purchase_supplier_credit_left(c.id);
  if p_amount_cents > v_most then
    perform public.refuse('DKG11', jsonb_build_object('field', 'amount', 'reason', 'above_credit', 'left_cents', v_most), 'the amount exceeds what is left of the credit');
  end if;
  select o.amount_cents - coalesce(sum(a.amount_cents), 0) into v_most
    from public.purchase_settlement_allocations a where a.workspace_id = o.workspace_id and a.obligation_id = o.id;
  if p_amount_cents > v_most then
    perform public.refuse('DKG11', jsonb_build_object('field', 'amount', 'reason', 'above_remaining', 'remaining_cents', v_most), 'the amount exceeds what remains of the payable');
  end if;

  insert into public.purchase_settlement_allocations
    (workspace_id, obligation_id, kind, amount_cents, credit_document_id, supplier_credit_id, request_id, actor_member_id)
  values (o.workspace_id, o.id, 'credit', p_amount_cents, c.credit_document_id, c.id, p_request_id, v_me)
  returning id into v_alloc;
  update public.purchase_obligations set revision = revision + 1 where id = o.id;
  if v_rule in ('sole', 'test_side') then
    perform public.record_sole_decision(p_workspace_id, v_me, 'credit_applied', p_amount_cents, o.currency, o.purchase_id);
  end if;

  select jsonb_build_object('allocation_id', v_alloc, 'obligation', public.purchase_obligation_json(po),
                            'credit', public.purchase_credit_note_json(c.credit_document_id)) into v_result
    from public.purchase_obligations po where po.id = o.id;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'use_credit', v_digest, v_result);
end;
$function$
