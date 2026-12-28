-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_proofs_asked(p_invoice invoices)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p_invoice.voided_at is null and p_invoice.credit_of_invoice_id is null and not (c.credited > 0 and c.credited >= p_invoice.total_cents)
    from (select coalesce(-sum(n.total_cents), 0) credited from public.invoices n
           where n.workspace_id = p_invoice.workspace_id and n.credit_of_invoice_id = p_invoice.id and n.voided_at is null) c;
$function$
