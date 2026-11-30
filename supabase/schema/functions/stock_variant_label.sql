-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_variant_label(p_variant_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select string_agg(d.name || ': ' || v.label, ' · ' order by d.name)
    from public.item_variant_values x
    join public.item_dimensions d on d.id = x.dimension_id
    join public.item_dimension_values v on v.id = x.value_id
   where x.variant_id = p_variant_id;
$function$
