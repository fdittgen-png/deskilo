-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_line_item(p_workspace_id uuid, p_supplier uuid, p_items jsonb, p_line jsonb)
 RETURNS TABLE(item_id uuid, variant_id uuid)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select f.item_id, f.variant_id from (
    select b.item_id, b.variant_id, 1 as step from public.interworkspace_buyer_item(p_workspace_id, p_supplier, p_line ->> 'article_code') b
    union all
    select s.id, null::uuid, 2 from public.services s
     where s.workspace_id = p_workspace_id and s.id = (p_items #>> array[p_line ->> 'id', 'item_id'])::uuid
       and p_items #> array[p_line ->> 'id', 'names'] = public.interworkspace_line_names(p_line)) f
   order by f.step limit 1;
$function$
