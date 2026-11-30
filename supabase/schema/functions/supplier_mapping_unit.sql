-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.supplier_mapping_unit(p_workspace_id uuid, p_item_id uuid, p_mapping_unit text)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
    when p_mapping_unit is not null then p_mapping_unit
    else (select g.purchase_unit from public.item_group_unit_values(p_item_id) g
           where g.purchase_unit is not null and g.purchase_num is not null
             and exists (select 1 from public.services s where s.id = p_item_id and s.workspace_id = p_workspace_id))
  end;
$function$
