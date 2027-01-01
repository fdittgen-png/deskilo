-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_line_credited(p_workspace_id uuid, p_invoice_id uuid, p_line text)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(sum((l #>> '{commercial,quantity}')::numeric), 0)
    from public.invoices n cross join lateral jsonb_array_elements(n.lines) l
   where n.workspace_id = p_workspace_id and n.credit_of_invoice_id = p_invoice_id and n.voided_at is null
     and n.credit_goods ->> 'to' is distinct from 'customer' and l #>> '{commercial,credits_line_id}' = p_line;
$function$
