-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.credit_note_lacks_deposit_line(p_invoice invoices, p_lines jsonb)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from jsonb_array_elements(p_invoice.lines) l where l #>> '{commercial,deposit,role}' = 'deducted')
     and ((select sum((l #>> '{commercial,amounts,gross_minor}')::bigint) from jsonb_array_elements(p_lines) l) > 0
          or exists (
            select 1 from (
              select l from jsonb_array_elements(p_invoice.lines || p_lines) l
              union all
              select l from public.invoices n cross join lateral jsonb_array_elements(n.lines) l
               where n.workspace_id = p_invoice.workspace_id and n.credit_of_invoice_id = p_invoice.id and n.voided_at is null) x
             group by (x.l ->> 'vat_percent')::numeric, x.l ->> 'vat_category'
            having sum((x.l #>> '{commercial,amounts,gross_minor}')::bigint) < 0
                or sum((x.l #>> '{commercial,amounts,net_minor}')::bigint) < 0))
$function$
