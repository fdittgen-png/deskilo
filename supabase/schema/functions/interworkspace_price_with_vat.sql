-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_price_with_vat(p_line jsonb, p_said jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  -- the price with VAT of a line of the seller, where the frozen amounts [p_said] are what a purchase order reckons from it
  select jsonb_build_object('cents', c.cents::bigint, 'percent', trim_scale(c.percent)::text)
    from (select (p_line ->> 'unit_price')::numeric * 100 as cents, (p_said #>> '{tax_facts,vat_percent}')::numeric as percent, (p_line ->> 'quantity')::numeric as quantity) c
   where p_line ->> 'basis' = 'gross' and (p_line ->> 'base_quantity')::numeric = 1 and c.percent > 0 and c.cents = trunc(c.cents)
     and public.vat_split_net(round(c.quantity * c.cents)::bigint, c.percent) = (p_said #>> '{amounts,net_minor}')::bigint
$function$
