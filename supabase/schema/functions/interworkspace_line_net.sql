-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_line_net(p_line jsonb)
 RETURNS numeric
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  -- what a line of the terms comes to before VAT: of a price with VAT the VAT leaves the amount, not the price a piece
  select case when p_line -> 'price_with_vat' is null then round((p_line ->> 'quantity')::numeric * (p_line ->> 'unit_price_cents')::numeric)
              else public.vat_split_net(round((p_line ->> 'quantity')::numeric * (p_line #>> '{price_with_vat,cents}')::numeric)::bigint, (p_line #>> '{price_with_vat,percent}')::numeric) end
$function$
