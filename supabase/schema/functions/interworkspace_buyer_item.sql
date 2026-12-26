-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_buyer_item(p_workspace_id uuid, p_supplier uuid, p_code text)
 RETURNS TABLE(item_id uuid, variant_id uuid)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select m.item_id, m.variant_id from public.supplier_item_mappings m
   where m.workspace_id = p_workspace_id and m.supplier_id = p_supplier and m.article_ref = btrim(p_code) and m.active limit 1;
$function$
