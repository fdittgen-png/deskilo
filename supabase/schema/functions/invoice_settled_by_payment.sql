-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_settled_by_payment(p_invoice_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from public.invoices i
      join public.invoice_matches m on m.invoice_id = i.id and m.status = 'confirmed' and m.paid_cents > 0
     where i.id = p_invoice_id
       and public.invoice_settled_cents(i.id) >= i.total_cents
       and coalesce((select sum(-c.total_cents) from public.invoices c
                      where c.workspace_id = i.workspace_id and c.credit_of_invoice_id = i.id and c.total_cents < 0
                        and c.currency = i.currency and c.voided_at is null and c.settled_by_invoice_id is null), 0)
           < i.total_cents);
$function$
