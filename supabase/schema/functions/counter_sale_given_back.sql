-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_sale_given_back(p_correction counter_receipts)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(sum(f.amount_minor), 0)::bigint
    from public.counter_refunds f join public.counter_receipts c on c.id = f.receipt_id
   where c.workspace_id = p_correction.workspace_id
     and (c.id = p_correction.id or c.corrects_receipt_id = p_correction.corrects_receipt_id);
$function$
