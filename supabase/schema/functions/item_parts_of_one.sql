-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_parts_of_one(p_item_id uuid, p_variant_id uuid, p_day date DEFAULT NULL::date)
 RETURNS TABLE(item_id uuid, variant_id uuid, quantity numeric)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  -- the items of the level, each once, with the revision it is made by
  v_level jsonb;
  v_goods jsonb := '[]'::jsonb;
  v_depth integer := 0;
begin
  v_level := jsonb_build_array(jsonb_build_object('i', p_item_id, 'v', p_variant_id, 'q', 1,
    'c', (select c.id from public.item_composition_in_use(p_item_id, p_variant_id, p_day) c)));
  loop
    v_goods := v_goods || coalesce((select jsonb_agg(e) from jsonb_array_elements(v_level) e where e ->> 'c' is null), '[]'::jsonb);
    exit when not exists (select 1 from jsonb_array_elements(v_level) e where e ->> 'c' is not null);
    v_depth := v_depth + 1;
    if v_depth > public.item_composition_levels_max() then
      raise exception 'item %: its composition has more than % levels', p_item_id, public.item_composition_levels_max() using errcode = 'XX000';
    end if;
    select jsonb_agg(jsonb_build_object('i', n.i, 'v', n.v, 'q', n.q, 'c', (select c.id from public.item_composition_in_use(n.i, n.v, p_day) c)))
      into v_level
      from (select p.component_item_id as i, p.component_variant_id as v,
                   sum(l.q * public.part_with_waste(public.stock_to_inventory(p.component_item_id, p.unit, p.quantity), p.waste_percent)) as q
              from jsonb_to_recordset(v_level) as l(q numeric, c uuid)
              join public.item_composition_parts p on p.composition_id = l.c
             group by p.component_item_id, p.component_variant_id) n;
  end loop;
  return query select g.i, g.v, sum(g.q) from jsonb_to_recordset(v_goods) as g(i uuid, v uuid, q numeric) group by g.i, g.v;
end;
$function$
