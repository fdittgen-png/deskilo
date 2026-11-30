-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_invoice_view(p_invoice_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('invoice_id', i.id, 'invoice_number', i.number,
           'period', i.period, 'total_cents', i.total_cents, 'currency', i.currency,
           'voided', i.voided_at is not null)
    from public.invoices i where i.id = p_invoice_id;
$function$
