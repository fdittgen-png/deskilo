-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_vat_amounts(p_workspace_id uuid, p_from date, p_to date)
 RETURNS TABLE(tax_point date, percent numeric, category text, credit_note boolean, gross_cents bigint, net_cents bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select v.day, v.percent, v.category, v.kind = 'correction', sum(v.gross_cents)::bigint, sum(v.net_cents)::bigint
    from public.till_vat_receipts(p_workspace_id, p_from, p_to) v
   where not v.left_out
   group by 1, 2, 3, 4
  having sum(v.gross_cents) <> 0 or sum(v.net_cents) <> 0;
$function$
