-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_orders_payment_states(p_workspace_id uuid, p_order_ids uuid[])
 RETURNS TABLE(order_id uuid, state text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with asked as materialized (
    select i.order_id, v.id as invoice_id, v.total_cents, m.paid_cents,
           -- an invoice that stands alone, with no credit note and nothing that waits, was returned or was given up: its one match says all
           v.voided_at is null and v.settled_by_invoice_id is null and v.total_cents >= 0 and v.kind is distinct from 'settlement'
             and (m.id is null or (m.status = 'confirmed' and m.writeoff_at is null and m.credit_ledger_id is null))
             and not exists (select 1 from public.invoices n where n.workspace_id = v.workspace_id and n.credit_of_invoice_id = v.id)
             and not exists (select 1 from public.invoice_match_payments p
                              where p.invoice_id = v.id and (p.credit_ledger_id is not null or p.event_id is not null)) as plain
      from public.customer_order_invoicings i
      join public.invoices v on v.id = i.invoice_id
      left join public.invoice_matches m on m.invoice_id = v.id
     where i.workspace_id = p_workspace_id and i.order_id = any (p_order_ids)
  )
  select a.order_id, case when a.total_cents <= coalesce(a.paid_cents, 0) then 'paid' when a.paid_cents > 0 then 'partly' else 'unpaid' end
    from asked a where a.plain
  union all
  -- every other one is asked of the one rule
  select a.order_id, s.state from asked a cross join lateral public.invoice_standing(a.invoice_id) s where not a.plain
$function$
