-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_purchase_price(l purchase_order_lines, p_sale jsonb, OUT cents bigint, OUT gross boolean)
 RETURNS record
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  -- the price a line of the buyer has after the seller's: its own while the two are the same, else the seller's, with VAT where the rate is the line's
  select case when x.same then l.unit_price_cents when x.gross then (p_sale #>> '{price_with_vat,cents}')::bigint else (p_sale ->> 'unit_price_cents')::bigint end,
         case when x.same then l.price_gross else x.gross end
    from (select public.interworkspace_same_price(p_sale, public.interworkspace_line_price(l, p_sale ->> 'quantity')) as same,
                 coalesce((p_sale #>> '{price_with_vat,percent}')::numeric = l.vat_rate_percent, false) as gross) x
$function$
