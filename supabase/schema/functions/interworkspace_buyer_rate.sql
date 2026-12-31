-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_buyer_rate(p_workspace_id uuid, p_item_id uuid, p_line jsonb)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  -- the buyer's own rate for a price with VAT of the seller, the item's first; none: the line has the price before VAT
  select r.id from public.vat_rates r left join public.services s on s.id = p_item_id and s.vat_rate_id = r.id
   where r.workspace_id = p_workspace_id and r.active and r.percent = (p_line #>> '{price_with_vat,percent}')::numeric
   order by s.id is null, r.is_default desc, r.id limit 1
$function$
