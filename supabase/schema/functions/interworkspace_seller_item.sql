-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_seller_item(p_workspace_id uuid, p_code text)
 RETURNS TABLE(item_id uuid, variant_id uuid)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select c.item_id, c.variant_id from public.item_codes c where c.workspace_id = p_workspace_id and c.code = btrim(p_code) limit 1;
$function$
