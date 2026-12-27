-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_agree(p_order interworkspace_orders, p_sales jsonb, p_purchase jsonb)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select p_sales is not null and p_purchase is not null and p_sales ->> 'currency' is not distinct from p_purchase ->> 'currency'
     and p_sales ->> 'wanted_on' is not distinct from p_purchase ->> 'wanted_on'
     and not exists (select 1 from public.interworkspace_paired(p_order.line_matches, p_sales, p_purchase) x
       where x.sale is null or x.purchase is null or (x.sale ->> 'quantity')::numeric <> (x.purchase ->> 'quantity')::numeric
          or x.sale ->> 'unit_price_cents' is distinct from x.purchase ->> 'unit_price_cents'
          or not public.interworkspace_same_thing(p_order, x.sale, x.purchase));
$function$
