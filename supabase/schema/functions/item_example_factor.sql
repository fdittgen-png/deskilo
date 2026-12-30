-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_example_factor(p_workspace_id uuid, p_draft jsonb, p_followed jsonb, p_unit text)
 RETURNS TABLE(num bigint, den bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select f.num, f.den
    from (select 0 as place, 0::bigint as ord, 1::bigint as num, 1::bigint as den where p_unit = p_draft ->> 'inventory_unit'
          union all
          select 1, u.ord, public.item_example_whole(u.e -> 'factor_num'), public.item_example_whole(u.e -> 'factor_den')
            from jsonb_array_elements(p_draft -> 'units') with ordinality u (e, ord) where u.e ->> 'unit' = p_unit
          union all
          select 2, g.ord, (g.e ->> 'num')::bigint, (g.e ->> 'den')::bigint
            from jsonb_array_elements(p_followed) with ordinality g (e, ord) where g.e ->> 'unit' = p_unit and g.e ->> 'num' is not null
          union all
          select 3, 0, c.num, c.den from public.unit_factor(p_workspace_id, null, p_unit, p_draft ->> 'inventory_unit') c) f
   order by f.place, f.ord limit 1
$function$
