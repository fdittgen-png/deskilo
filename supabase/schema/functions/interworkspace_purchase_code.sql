-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_purchase_code(p_workspace_id uuid, p_supplier uuid, p_item uuid, OUT code text, OUT several boolean)
 RETURNS record
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select f.code, f.codes > 0 and f.code is null
    from (select count(*) as codes,
                 case when count(*) = 1 then min(m.article_ref)
                      when count(*) filter (where m.variant_id is null) = 1 then min(m.article_ref) filter (where m.variant_id is null)
                      when count(*) filter (where m.variant_id is null and m.preferred) = 1
                        then min(m.article_ref) filter (where m.variant_id is null and m.preferred) end as code
            from public.supplier_item_mappings m
           where m.workspace_id = p_workspace_id and m.supplier_id = p_supplier and m.item_id = p_item and m.active) f;
$function$
