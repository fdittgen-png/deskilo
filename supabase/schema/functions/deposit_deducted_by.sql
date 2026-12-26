-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.deposit_deducted_by(p_invoice_id uuid, p_except uuid DEFAULT NULL::uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select f.number
    from public.customer_quote_deposits d
    join public.invoices f on f.workspace_id = d.workspace_id and f.voided_at is null and f.credit_of_invoice_id is null
     and f.lines @> jsonb_build_array(jsonb_build_object('commercial', jsonb_build_object('deposit',
           jsonb_build_object('role', 'deducted', 'invoice_id', d.invoice_id))))
    cross join lateral jsonb_array_elements(f.lines) l
   where d.invoice_id = p_invoice_id and f.id is distinct from p_except
     and l #>> '{commercial,deposit,role}' = 'deducted' and l #>> '{commercial,deposit,invoice_id}' = p_invoice_id::text
     -- below zero, and a credit note's line gives it back above zero
     and (l #>> '{commercial,amounts,gross_minor}')::bigint + coalesce((
           select sum((c #>> '{commercial,amounts,gross_minor}')::bigint)
             from public.invoices n cross join lateral jsonb_array_elements(n.lines) c
            where n.workspace_id = f.workspace_id and n.credit_of_invoice_id = f.id and n.voided_at is null
              and c #>> '{commercial,credits_line_id}' = l #>> '{commercial,line_id}'), 0) < 0
   order by f.issued_at limit 1
$function$
