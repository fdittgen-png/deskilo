-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reverse_purchase_allocation_v1(p_workspace_id uuid, p_allocation_id uuid, p_revision integer, p_reason text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  a public.purchase_settlement_allocations;
  o public.purchase_obligations;
  c public.ledger_entries;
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
  if btrim(coalesce(p_reason, '')) = '' then raise exception 'state why it is reversed'; end if;
  v_digest := md5(v_me::text || p_allocation_id::text || coalesce(p_revision, 0)::text
                  || btrim(p_reason));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'reverse', v_digest);
  if v_done is not null then return v_done; end if;

  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into a from public.purchase_settlement_allocations
   where id = p_allocation_id and workspace_id = p_workspace_id;
  if a.id is null then raise exception 'unknown allocation'; end if;
  select * into o from public.purchase_obligations
   where id = a.obligation_id and workspace_id = p_workspace_id for update;
  -- what a supplier owes, used for a bill, is given back; a note set against its own bill stays
  if a.kind <> 'payment' and not (a.kind = 'credit' and a.supplier_credit_id is not null) then raise exception 'only a payment can be reversed'; end if;
  if o.creditor_member_id = v_me then
    -- the amount compared is the whole claim, so that a payment in parts is judged as one
    v_rule := public.may_decide_own(p_workspace_id, 'recordOutgoingPayments', v_me, o.amount_cents, o.currency);
    if v_rule is null then
      perform public.refuse_own_decision(p_workspace_id, 'recordOutgoingPayments', v_me,
        'another person must reverse the payment of your own claim');
    end if;
  end if;
  if o.revision <> coalesce(p_revision, 0) then raise exception 'stale revision'; end if;
  if exists (select 1 from public.purchase_settlement_allocations r
              where r.original_allocation_id = a.id) then
    raise exception 'this payment is already reversed';
  end if;
  if o.creditor_kind = 'member' and public.purchase_obligation_invoice(o) is not null then
    raise exception 'this claim is already applied to an invoice';
  end if;
  if o.creditor_kind = 'member' then
    select * into c from public.ledger_entries where id = o.legacy_member_credit_id;
    insert into public.ledger_entries
      (workspace_id, member_id, kind, category, amount_cents, description, period,
       occurred_on, vat_percent)
    values (o.workspace_id, o.creditor_member_id, 'credit', 'reimbursement', a.amount_cents::int,
            left(btrim(p_reason), 200), c.period, null, 0)
    returning id into v_ledger;
  end if;
  insert into public.purchase_settlement_allocations
    (workspace_id, obligation_id, payment_id, kind, amount_cents, original_allocation_id,
     credit_document_id, supplier_credit_id, ledger_entry_id, reason, request_id, actor_member_id)
  values (o.workspace_id, o.id, a.payment_id, 'reversal', -a.amount_cents, a.id,
          a.credit_document_id, a.supplier_credit_id, v_ledger, left(btrim(p_reason), 300), p_request_id, v_me)
  returning id into v_alloc;
  update public.outgoing_payments set state = 'reversed', revision = revision + 1
   where id = a.payment_id;
  update public.purchase_obligations set revision = revision + 1 where id = o.id;
  if v_rule in ('sole', 'test_side') then
    perform public.record_sole_decision(p_workspace_id, v_me, 'payment_reversed', a.amount_cents, o.currency, o.purchase_id);
  end if;

  select public.purchase_obligation_json(po) into v_result
    from public.purchase_obligations po where po.id = o.id;
  v_result := jsonb_build_object('allocation_id', v_alloc, 'obligation', v_result);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'reverse', v_digest, v_result);
end;
$function$
