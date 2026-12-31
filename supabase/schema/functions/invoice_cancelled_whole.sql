-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_cancelled_whole(p_invoice_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((
    select i.voided_at is not null
           or exists (select 1 from public.invoices c where c.workspace_id = i.workspace_id and c.credit_of_invoice_id = i.id
                       and c.voided_at is null having -sum(c.total_cents) >= i.total_cents)
      from public.invoices i where i.id = p_invoice_id), false)
$function$
