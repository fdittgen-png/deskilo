-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_region_missing(p_seller jsonb, p_buyer jsonb, p_seller_country text)
 RETURNS text[]
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select array_remove(array[
    case when coalesce(public.postal_region_rules()
                         -> upper(btrim(coalesce(p_seller_country, ''))) ->> 'invoice', 'none')
                in ('seller', 'everyParty')
              and btrim(coalesce(p_seller ->> 'subdivision', '')) = ''
         then 'seller_region' end,
    case when coalesce(public.postal_region_rules()
                         -> upper(btrim(coalesce(p_seller_country, ''))) ->> 'invoice', 'none')
                = 'everyParty'
              and upper(btrim(coalesce(nullif(p_buyer ->> 'country', ''), p_seller_country, '')))
                  = upper(btrim(coalesce(p_seller_country, '')))
              and btrim(coalesce(p_buyer ->> 'subdivision', '')) = ''
         then 'buyer_region' end], null)
$function$
