-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_still_due_cents(p_invoice_id uuid)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select i.total_cents
         - coalesce((select m.paid_cents from public.invoice_matches m
                      where m.invoice_id = i.id), 0)
         - coalesce((select sum(p.amount_cents) from public.invoice_match_payments p
                       join public.events e on e.id = p.event_id
                      where p.invoice_id = i.id and e.status = 'pending'
                        and coalesce(e.payload ->> 'additional', 'false') = 'true'), 0)
    from public.invoices i where i.id = p_invoice_id;
$function$
