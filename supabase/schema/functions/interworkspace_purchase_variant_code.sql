-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_purchase_variant_code(p_workspace_id uuid, p_supplier uuid, p_item uuid, p_variant uuid)
 RETURNS TABLE(code text, several boolean, of_item boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select c.code, c.several, false from public.interworkspace_purchase_code(p_workspace_id, p_supplier, p_item) c where p_variant is null
  union all
  select f.code, f.codes > 0 and f.code is null, f.code is not null and f.own = 0
    from (select max(g.own) as own, count(*) as codes,
                 case when count(*) = 1 then min(g.article_ref)
                      when count(*) filter (where g.preferred) = 1 then min(g.article_ref) filter (where g.preferred) end as code
            from (select m.article_ref, m.preferred, m.variant_id, count(m.variant_id) over () as own from public.supplier_item_mappings m
                   where m.workspace_id = p_workspace_id and m.supplier_id = p_supplier and m.item_id = p_item and m.active
                     and (m.variant_id is null or m.variant_id = p_variant)) g
           where (g.variant_id is not null) = (g.own > 0)) f
   where p_variant is not null;
$function$
