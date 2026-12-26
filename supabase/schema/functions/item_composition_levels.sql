-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_composition_levels(p_item_id uuid, p_up boolean)
 RETURNS integer
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_level uuid[] := array[p_item_id];
  v_count integer := 0;
begin
  loop
    select array_agg(distinct case when p_up then c.item_id else p.component_item_id end) into v_level
      from public.item_composition_parts p join public.item_compositions c on c.id = p.composition_id
     where ((p_up and p.component_item_id = any (v_level)) or (not p_up and c.item_id = any (v_level)))
       and not exists (select 1 from public.item_compositions n
                        where n.item_id = c.item_id and n.variant_id is not distinct from c.variant_id and n.revision > c.revision);
    exit when v_level is null or v_count > public.item_composition_levels_max();
    v_count := v_count + 1;
  end loop;
  return v_count;
end;
$function$
