-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_unit_price(p_workspace_id uuid, p_item_id uuid, p_unit text)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.item_unit_price_from(p_workspace_id, p_item_id, p_unit,
    (select coalesce(public.item_promo_price(s), s.price_cents)::bigint
       from public.services s where s.id = p_item_id and s.workspace_id = p_workspace_id), true);
$function$
