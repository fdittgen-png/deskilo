-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_movement_again(p_workspace_id uuid, p_movement_id uuid)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(sum(b.quantity), 0) from public.goods_movement_back(p_workspace_id, p_movement_id) b where b.goods_again;
$function$
