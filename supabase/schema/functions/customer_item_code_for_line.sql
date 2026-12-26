-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_item_code_for_line(p_workspace_id uuid, p_customer_id uuid, p_item_id text, p_variant_id text, p_unit text)
 RETURNS SETOF customer_item_codes
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select c.*
    from public.customer_item_codes c
   where c.workspace_id = p_workspace_id and c.customer_id = p_customer_id and c.preferred and c.active
     and c.item_id::text = p_item_id and c.variant_id::text is not distinct from nullif(p_variant_id, '')
     and (c.unit is null or c.unit = p_unit)
   order by c.unit nulls last limit 1
$function$
