-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_credit_note_json(p_purchase_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
           'purchase_id', d.id, 'reference', d.original_reference, 'bill_id', d.original_document_id, 'currency', d.currency,
           'applied_cents', coalesce((select sum(a.amount_cents) from public.purchase_settlement_allocations a
                                       where a.credit_document_id = d.id and a.supplier_credit_id is null), 0),
           'supplier_credit_id', c.id,
           'owed_cents', coalesce(c.amount_cents, 0),
           'left_cents', coalesce(public.purchase_supplier_credit_left(c.id), 0),
           'refunds', coalesce((select jsonb_agg(jsonb_build_object(
                'refund_id', r.id, 'line_id', r.line_id, 'amount_cents', r.amount_cents, 'received_on', r.received_on)
                order by r.received_on, r.id)
              from public.purchase_supplier_refunds r
             where r.supplier_credit_id = c.id and r.original_refund_id is null
               and not exists (select 1 from public.purchase_supplier_refunds b where b.original_refund_id = r.id)), '[]'::jsonb),
           'uses', coalesce((select jsonb_agg(jsonb_build_object(
                'allocation_id', a.id, 'obligation_id', a.obligation_id, 'purchase_id', b.id, 'reference', b.original_reference,
                'amount_cents', a.amount_cents, 'used_on', (coalesce(a.happened_at, a.created_datetime) at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date)
                order by coalesce(a.happened_at, a.created_datetime), a.id)
              from public.purchase_settlement_allocations a
              join public.purchase_obligations o on o.id = a.obligation_id
              join public.purchase_documents b on b.id = o.purchase_id
             where a.supplier_credit_id = c.id and a.kind = 'credit'
               and not exists (select 1 from public.purchase_settlement_allocations r where r.original_allocation_id = a.id)), '[]'::jsonb))
    from public.purchase_documents d
    join public.workspaces w on w.id = d.workspace_id
    left join public.purchase_supplier_credits c on c.credit_document_id = d.id
   where d.id = p_purchase_id and d.kind = 'credit_note' and d.state = 'approved';
$function$
