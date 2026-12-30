-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_obligation_json(p_ob purchase_obligations)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_inv jsonb := public.purchase_obligation_invoice(p_ob);
  v_paid bigint;
  v_applied bigint;
begin
  select coalesce(sum(a.amount_cents), 0) into v_paid
    from public.purchase_settlement_allocations a
   where a.workspace_id = p_ob.workspace_id and a.obligation_id = p_ob.id;
  v_applied := case when v_inv is null then 0 else p_ob.amount_cents - v_paid end;
  return jsonb_build_object(
    'id', p_ob.id, 'purchase_id', p_ob.purchase_id,
    'creditor_kind', p_ob.creditor_kind,
    'creditor_id', coalesce(p_ob.creditor_member_id, p_ob.creditor_supplier_id),
    'amount_cents', p_ob.amount_cents, 'currency', p_ob.currency,
    'due_on', p_ob.due_on, 'state', p_ob.state, 'hold_reason', p_ob.hold_reason,
    'hold_expected_cents', p_ob.hold_expected_cents,
    'release_reason', p_ob.release_reason, 'released_at', p_ob.released_at,
    'revision', p_ob.revision,
    'paid_cents', v_paid,
    'creditor_name', (select s.name from public.suppliers s
                       where s.workspace_id = p_ob.workspace_id and s.id = p_ob.creditor_supplier_id),
    'mine', exists (select 1 from public.members m
                     where m.workspace_id = p_ob.workspace_id and m.id = p_ob.creditor_member_id
                       and m.user_id = auth.uid()),
    'own', public.purchase_obligation_own(p_ob),
    'applied_cents', v_applied,
    'remaining_cents', case when p_ob.state = 'cancelled' then 0
                            else p_ob.amount_cents - v_paid - v_applied end,
    'applied_invoice', v_inv,
    'credit_notes', case when p_ob.creditor_kind = 'supplier' then coalesce((
        select jsonb_agg(public.purchase_credit_note_json(n.id) order by n.decided_at, n.id) from public.purchase_documents n
         where n.workspace_id = p_ob.workspace_id and n.original_document_id = p_ob.purchase_id
           and n.kind = 'credit_note' and n.state = 'approved' and n.gives_way_to is null), '[]'::jsonb) else '[]'::jsonb end,
    'withdrawal', case when p_ob.creditor_kind = 'supplier' then public.purchase_withdrawal_json(p_ob.purchase_id) end,
    'allocations', coalesce((select jsonb_agg(jsonb_build_object(
        'id', a.id, 'kind', a.kind, 'amount_cents', a.amount_cents,
        'payment_id', a.payment_id, 'original_allocation_id', a.original_allocation_id,
        'supplier_credit_id', a.supplier_credit_id,
        'paid_on', coalesce(p.reported_paid_on,
                            (coalesce(a.happened_at, a.created_datetime) at time zone 'UTC')::date),
        'method', case when a.kind in ('offset', 'credit') then a.kind
                       when a.credit_document_id is not null then 'credit' else p.method end,
        'reference', case a.kind
                       when 'offset' then (select i.number from public.invoices i
                                            where i.id = a.invoice_id)
                       when 'credit' then (select d.original_reference
                                             from public.purchase_documents d
                                            where d.id = a.credit_document_id)
                       else p.reference end,
        'reversed', exists (select 1 from public.purchase_settlement_allocations r
                             where r.original_allocation_id = a.id))
        order by coalesce(a.happened_at, a.created_datetime), a.id)
        from public.purchase_settlement_allocations a
        left join public.outgoing_payments p
          on p.workspace_id = a.workspace_id and p.id = a.payment_id
       where a.workspace_id = p_ob.workspace_id and a.obligation_id = p_ob.id), '[]'::jsonb));
end;
$function$
