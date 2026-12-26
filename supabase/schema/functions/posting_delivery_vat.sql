-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.posting_delivery_vat(p_lines jsonb, p_percent numeric, p_category text)
 RETURNS bigint
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(sum((l ->> 'amount_cents')::bigint - public.invoice_line_net_cents(l)), 0)::bigint
    from jsonb_array_elements(coalesce(p_lines, '[]'::jsonb)) l
   where public.invoice_line_due_at_delivery(l) and (l ->> 'vat_percent')::numeric = p_percent
     and coalesce(nullif(l ->> 'vat_category', ''), 'S') = coalesce(nullif(p_category, ''), 'S')
$function$
