-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_seller_code(p_workspace_id uuid, p_item uuid, p_variant uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select c.code from public.item_codes c
   where c.workspace_id = p_workspace_id and c.item_id = p_item and c.variant_id is not distinct from p_variant
   order by (c.kind = 'own') desc, (c.unit is null) desc, c.code limit 1;
$function$
