-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_same_price(p_a jsonb, p_b jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  -- the price before VAT is the same, and where both say one with VAT, that too; a side that says none has nothing against it
  select p_a ->> 'unit_price_cents' is not distinct from p_b ->> 'unit_price_cents'
     and coalesce(p_a -> 'price_with_vat' = p_b -> 'price_with_vat', true)
$function$
