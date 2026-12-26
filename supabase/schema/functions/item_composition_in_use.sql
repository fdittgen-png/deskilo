-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_composition_in_use(p_item_id uuid, p_variant_id uuid, p_day date DEFAULT NULL::date)
 RETURNS SETOF item_compositions
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select c.*
    from public.item_compositions c
   where c.item_id = p_item_id and (c.variant_id is null or c.variant_id = p_variant_id)
     and (p_day is null or c.valid_from <= p_day)
     and not exists (select 1 from public.item_compositions n
                      where n.item_id = c.item_id and n.variant_id is not distinct from c.variant_id and n.revision > c.revision
                        and (p_day is null or n.valid_from <= p_day))
     and exists (select 1 from public.item_composition_parts p where p.composition_id = c.id)
   order by c.variant_id nulls last
   limit 1
$function$
