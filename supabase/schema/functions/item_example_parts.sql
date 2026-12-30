-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_example_parts(p_workspace_id uuid, p_draft jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('name', public.item_part_name(n.item_id, n.variant_id),
           'quantity', trim_scale(public.stock_kept(n.quantity))::text, 'unit', s.inventory_unit) order by n.first, s.name, s.id), '[]'::jsonb)
    from (select o.item_id, o.variant_id, min(c.ord) as first,
                 sum(o.quantity * public.part_with_waste(
                   public.stock_to_inventory((c.e ->> 'item_id')::uuid, nullif(c.e ->> 'unit', ''), (c.e ->> 'quantity')::numeric),
                   coalesce(c.e ->> 'waste_percent', '0')::numeric)) as quantity
            from jsonb_array_elements(p_draft -> 'components') with ordinality c (e, ord)
           cross join lateral public.item_parts_of_one((c.e ->> 'item_id')::uuid, nullif(c.e ->> 'variant_id', '')::uuid,
                                                       public.workspace_today(p_workspace_id)) o
           group by o.item_id, o.variant_id) n
    join public.services s on s.id = n.item_id
$function$
