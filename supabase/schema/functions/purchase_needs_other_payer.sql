-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_needs_other_payer(p_ob purchase_obligations, p_member_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select m.minor > 0
         and coalesce(public.purchase_amount_functional(p_ob.purchase_id, p_ob.amount_cents, p_member_id) >= m.minor, true)
    from (select public.workspace_limit_minor(p_ob.workspace_id, 'purchase.payment_checker_from_units') as minor) m;
$function$
