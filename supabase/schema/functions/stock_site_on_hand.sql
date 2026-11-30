-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_site_on_hand(p_workspace_id uuid, p_item_id uuid, p_variant_id uuid, p_site_id uuid)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(sum(b.quantity), 0)
    from public.stock_balances b
   where b.workspace_id = p_workspace_id and b.item_id = p_item_id
     and (p_variant_id is null or b.variant_id = p_variant_id)
     and public.stock_real_site(b.location_id) = p_site_id
$function$
