-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_notes_to_give_back(p_obligation_id uuid)
 RETURNS TABLE(allocation_id uuid, credit_document_id uuid, supplier_credit_id uuid, amount_cents bigint, place bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select a.id, a.credit_document_id, a.supplier_credit_id, a.amount_cents, row_number() over (order by a.created_datetime desc, a.id) -- real time: which note was applied last is evidence
    from public.purchase_settlement_allocations a
    join public.purchase_documents n on n.id = a.credit_document_id and n.workspace_id = a.workspace_id
   where a.obligation_id = p_obligation_id and a.kind = 'credit' and n.state = 'approved' and n.gives_way_to is null
     and not exists (select 1 from public.purchase_settlement_allocations r where r.original_allocation_id = a.id)
     and (a.supplier_credit_id is not null
          or not exists (select 1 from public.purchase_supplier_credits c where c.credit_document_id = a.credit_document_id));
$function$
