-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_promo_price(p_item services)
 RETURNS integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p_item.promo_price_cents
   where p_item.promo_price_cents is not null
     and public.feature_effective(p_item.workspace_id, 'promotions')
     and (p_item.promo_from is null or p_item.promo_from <= public.workspace_today(p_item.workspace_id))
     and (p_item.promo_until is null or public.workspace_today(p_item.workspace_id) <= p_item.promo_until)
$function$
