-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_same_price(p_a jsonb, p_b jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  -- the price before VAT is the same, and where both say one with VAT, that too. Where only one says it, the lines come to the same amount
  -- before VAT, but for the cent of one rounding: over many pieces the rounded price a piece is another amount
  select p_a ->> 'unit_price_cents' is not distinct from p_b ->> 'unit_price_cents'
     and case when p_a -> 'price_with_vat' is null and p_b -> 'price_with_vat' is null then true
              when p_a -> 'price_with_vat' is null or p_b -> 'price_with_vat' is null
                then coalesce(abs(public.interworkspace_line_net(p_a) - public.interworkspace_line_net(p_b)) <= 1, false)
              else p_a -> 'price_with_vat' = p_b -> 'price_with_vat' end
$function$
