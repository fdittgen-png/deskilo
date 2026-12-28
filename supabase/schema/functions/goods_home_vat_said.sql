-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_home_vat_said(p_quote_id uuid, p_order_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(x.r order by (x.r ->> 'from') collate "C", (x.r ->> 'to') collate "C"), '[]'::jsonb) from (
    select distinct on (h.country_from, h.country_to) public.goods_home_vat_told(h) as r
      from public.goods_home_vat_records h
     where h.quote_id = p_quote_id or h.order_id = p_order_id
        or h.quote_id = (select o.origin_quote_id from public.customer_orders o where o.id = p_order_id)
     order by h.country_from, h.country_to, h.recorded_at desc) x;
$function$
