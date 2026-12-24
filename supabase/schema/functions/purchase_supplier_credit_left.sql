-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_supplier_credit_left(p_credit_id uuid)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select c.amount_cents
       - coalesce((select sum(a.amount_cents) from public.purchase_settlement_allocations a where a.supplier_credit_id = c.id), 0)::bigint
       - coalesce((select sum(r.amount_cents) from public.purchase_supplier_refunds r where r.supplier_credit_id = c.id), 0)::bigint
    from public.purchase_supplier_credits c where c.id = p_credit_id;
$function$
