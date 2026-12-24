-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_variance(p_purchase_id uuid)
 RETURNS TABLE(agrees boolean, expected_cents bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select o.currency = d.currency
           and abs(public.purchase_billed_net_cents(d.id) - x.expected) * 100
               <= coalesce((public.setting_value(d.workspace_id, 'purchase.variance_tolerance_percent') #>> '{}')::numeric, 0) * x.expected,
         x.expected
    from public.purchase_documents d
    join public.purchase_orders o on o.id = d.purchase_order_id and o.workspace_id = d.workspace_id
   cross join lateral (
     select greatest(public.purchase_order_expected_cents(o.id)
              - coalesce((select sum(public.purchase_billed_net_cents(b.id)) from public.purchase_documents b
                           where b.workspace_id = d.workspace_id and b.purchase_order_id = o.id
                             and b.kind = 'bill' and b.state = 'approved' and b.id <> d.id), 0), 0)::bigint as expected) x
   where d.id = p_purchase_id;
$function$
