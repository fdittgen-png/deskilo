-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_order_unit_known(p_workspace_id uuid, p_item uuid, p_unit text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select btrim(coalesce(p_unit, '')) = '' or public.unit_is_pickable(p_workspace_id, p_unit, p_item)
     and (not exists (select 1 from public.services s where s.id = p_item and s.stockable) or exists (select 1 from public.stock_unit_factor(p_item, btrim(p_unit))))
$function$
