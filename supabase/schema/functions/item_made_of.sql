-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_made_of(p_item_id uuid, p_variant_id uuid, p_day date)
 RETURNS TABLE(item_id uuid, variant_id uuid, unit text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with recursive made (composition_id, depth) as (
    select c.id, 1 from public.item_composition_in_use(p_item_id, p_variant_id, p_day) c
    union
    select n.id, m.depth + 1
      from made m
      join public.item_composition_parts p on p.composition_id = m.composition_id
     cross join lateral public.item_composition_in_use(p.component_item_id, p.component_variant_id, p_day) n
     where m.depth <= public.item_composition_levels_max()
  )
  select distinct p.component_item_id, p.component_variant_id, p.unit
    from made m join public.item_composition_parts p on p.composition_id = m.composition_id
$function$
