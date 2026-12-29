-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.vat_return_amounts(p_workspace_id uuid, p_start date, p_end date)
 RETURNS TABLE(invoice_id uuid, tax_point date, percent numeric, category text, credit_note boolean, gross_cents bigint, net_cents bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select x.invoice_id, x.tax_point, x.percent, x.category, x.credit_note, x.gross_cents, x.net_cents
    from (select a.invoice_id, a.tax_point, a.percent, a.category, a.credit_note, sum(a.gross_cents)::bigint as gross_cents, sum(a.net_cents)::bigint as net_cents,
                 min(a.n) as n
            from public.vat_return_parts(p_workspace_id, p_start, p_end)
                   with ordinality a (invoice_id, tax_point, percent, category, credit_note, gross_cents, net_cents, at_delivery, n)
           group by a.invoice_id, a.tax_point, a.percent, a.category, a.credit_note
          having sum(a.gross_cents) <> 0 or sum(a.net_cents) <> 0
          union all
          -- the till: no invoice behind it
          select null, t.tax_point, t.percent, t.category, t.credit_note, t.gross_cents, t.net_cents, null
            from public.till_vat_amounts(p_workspace_id, p_start, p_end) t) x
   order by x.n nulls last, x.tax_point, x.credit_note, x.percent desc, x.category collate "C"
$function$
