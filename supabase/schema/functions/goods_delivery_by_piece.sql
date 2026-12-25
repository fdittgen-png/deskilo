-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_delivery_by_piece(p_workspace_id uuid, p_item services)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(p_item.tracking = 'serial' and public.feature_effective(p_workspace_id, 'stockTags')
                  and public.item_effective_core(p_item.id) #>> '{parameters,tag_mode,value}' = 'per_unit', false)
$function$
