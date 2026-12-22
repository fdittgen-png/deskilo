-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_paid_from_kept_credit_cents(p_invoice_id uuid)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(sum(p.amount_cents), 0)::bigint
    from public.invoice_match_payments p
    join public.credit_note_refunds r on r.ledger_id = p.payment_ledger_id and r.way = 'credit'
    left join public.events e on e.id = p.event_id
   where p.invoice_id = p_invoice_id and coalesce(e.status, 'confirmed') = 'confirmed';
$function$
