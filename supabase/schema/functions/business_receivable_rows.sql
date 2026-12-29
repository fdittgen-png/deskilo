-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_receivable_rows(p_workspace_id uuid)
 RETURNS TABLE(id uuid, number text, issued_at timestamp with time zone, due_on date, member_id uuid, member_name text, currency text, total_cents bigint, still_due_cents bigint, awaiting_cents bigint, bucket text, payout_waiting_cents bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with claimed as materialized (
    select distinct o.invoice_id from public.open_claim_invoices(p_workspace_id) o
  ), base as (
    select i.id, i.number, i.issued_at,
           (select max(mat.due_on) from public.invoice_maturities mat
             where mat.invoice_id = i.id) as due_on,
           public.member_record_kept(i.member_id) as member_id, i.member_name, i.currency, i.total_cents::bigint as total_cents,
           -- a credit note is listed until nothing is left to pay back and no payout of it waits
           b.to_pay_back as refund_due, b.payout_waiting, b.to_collect as still_due, b.waiting as awaiting,
           exists (select 1 from claimed c where c.invoice_id = i.id) as in_claim,
           public.invoice_payment_received(i.id) as received
      from public.invoices i
     cross join lateral public.invoice_balance(i.id) b
     where i.workspace_id = p_workspace_id
       and i.voided_at is null and i.settled_by_invoice_id is null
  )
  select b.id, b.number, b.issued_at, b.due_on, b.member_id, b.member_name,
         b.currency, b.total_cents,
         case when b.total_cents < 0 then b.refund_due else b.still_due end::bigint,
         case when b.total_cents < 0 then 0 else b.awaiting end::bigint,
         case when b.total_cents < 0 then 'refund_due'
              when b.received then 'received_unmatched'
              when b.in_claim then 'declared'
              when b.still_due > 0 then 'to_collect'
              else 'awaiting' end,
         b.payout_waiting
    from base b
   where (b.total_cents < 0 and (b.refund_due > 0 or b.payout_waiting > 0))
      or (b.total_cents >= 0 and (b.still_due > 0 or b.awaiting > 0));
$function$
