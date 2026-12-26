-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_composition_reaches(p_component uuid, p_item_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with recursive below (item_id) as (
    select p_component
    union
    select p.component_item_id
      from below b
      join public.item_compositions c on c.item_id = b.item_id
       and not exists (select 1 from public.item_compositions n
                        where n.item_id = c.item_id and n.variant_id is not distinct from c.variant_id and n.revision > c.revision)
      join public.item_composition_parts p on p.composition_id = c.id
  )
  select exists (select 1 from below where item_id = p_item_id)
$function$
