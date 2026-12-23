-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_refund_offers(p_workspace_id uuid, p_currency text, p_amount_cents bigint)
 RETURNS TABLE(invoice_id uuid, refund_id uuid, paid_at timestamp with time zone)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with notes as (
    select i.id, x.matched_at,
           x.paid_cents - coalesce((select sum(r.amount_cents) from public.credit_note_refunds r
                                     where r.invoice_id = i.id and r.status = 'confirmed'), 0) as unrecorded,
           exists (select 1 from public.bank_statement_lines o
                    where o.invoice_id = i.id and o.amount_cents < 0 and o.refund_id is null) as held
      from public.invoices i
      join public.invoice_matches x on x.invoice_id = i.id
     where i.workspace_id = p_workspace_id and i.total_cents < 0 and i.voided_at is null
       and i.currency = p_currency and x.resolution = 'refunded' and x.status = 'confirmed'
  )
  select n.id, r.id, r.paid_at
    from notes n
    join public.credit_note_refunds r on r.invoice_id = n.id
   where r.status = 'confirmed' and r.way is distinct from 'credit' and r.amount_cents = p_amount_cents
     and not (n.held and n.unrecorded = 0)
     and not exists (select 1 from public.bank_statement_lines o where o.refund_id = r.id)
  union all
  select n.id, null::uuid, n.matched_at
    from notes n
   where n.unrecorded = p_amount_cents and n.unrecorded > 0 and not n.held;
$function$
