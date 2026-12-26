-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.vat_return_amounts(p_workspace_id uuid, p_start date, p_end date)
 RETURNS TABLE(invoice_id uuid, tax_point date, percent numeric, category text, credit_note boolean, gross_cents bigint, net_cents bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select a.invoice_id, a.tax_point, a.percent, a.category, a.credit_note, sum(a.gross_cents)::bigint, sum(a.net_cents)::bigint
    from public.vat_return_parts(p_workspace_id, p_start, p_end)
           with ordinality a (invoice_id, tax_point, percent, category, credit_note, gross_cents, net_cents, at_delivery, n)
   group by a.invoice_id, a.tax_point, a.percent, a.category, a.credit_note
  having sum(a.gross_cents) <> 0 or sum(a.net_cents) <> 0
   order by min(a.n)
$function$
