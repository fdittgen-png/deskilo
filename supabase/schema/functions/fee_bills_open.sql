-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.fee_bills_open(p_workspace_id uuid, p_from date, p_to date)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('purchase_id', d.id, 'supplier', su.name, 'reference', d.original_reference,
                                               'day', d.original_date, 'left_cents', x.left_cents) order by d.original_date, d.id), '[]'::jsonb)
    from public.purchase_documents d
    join public.expense_categories c on c.id = d.category_id and c.code = 'bank_charges'
    join public.purchase_obligations o on o.workspace_id = d.workspace_id and o.purchase_id = d.id and o.creditor_kind = 'supplier'
    join public.suppliers su on su.id = d.supplier_id
    cross join lateral (
      select o.amount_cents + coalesce((select sum(r.amount_cents) from public.bank_line_recorded_parts r where r.fee_purchase_id = d.id), 0) as left_cents) x
   where d.workspace_id = p_workspace_id and d.kind = 'bill' and d.state = 'approved' and d.gives_way_to is null
     and d.original_date between p_from and p_to and d.source_bank_line_id is null
     and d.currency = (select upper(w.currency_code) from public.workspaces w where w.id = p_workspace_id)
     and x.left_cents > 0
     and o.amount_cents <= coalesce((select sum(a.amount_cents) from public.purchase_settlement_allocations a where a.obligation_id = o.id), 0)
     and not exists (select 1 from public.purchase_settlement_allocations a
                      where a.obligation_id = o.id
                        and (exists (select 1 from public.bank_statement_lines l where l.outgoing_payment_id = a.payment_id)
                             or exists (select 1 from public.bank_line_payments b where b.outgoing_payment_id = a.payment_id)));
$function$
