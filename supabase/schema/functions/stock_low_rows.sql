-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_low_rows(p_workspace_id uuid, p_site_id uuid)
 RETURNS TABLE(point_id uuid, item_id uuid, item_name text, unit text, variant_id uuid, site_id uuid, site_code text, on_hand numeric, reorder_point numeric, proposed numeric, since timestamp with time zone)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select x.* from (
    select r.id, r.item_id, s.name, s.inventory_unit, r.variant_id, r.site_id, l.code,
           public.stock_site_on_hand(r.workspace_id, r.item_id, r.variant_id, r.site_id) as on_hand,
           r.reorder_point,
           case when r.reorder_quantity is not null then r.reorder_quantity
                when r.target_quantity is not null
                  then greatest(r.target_quantity - public.stock_site_on_hand(r.workspace_id, r.item_id, r.variant_id, r.site_id), 0)
           end as proposed,
           (select e.created_at from public.events e
             where e.workspace_id = r.workspace_id and e.type = 'stock_low'
               and e.payload ->> 'point' = r.id::text and not (e.payload ? 'ended')
             order by e.created_at limit 1) as since
      from public.stock_reorder_points r
      join public.services s on s.id = r.item_id
      join public.stock_locations l on l.id = r.site_id
     where r.workspace_id = p_workspace_id and r.active and (p_site_id is null or r.site_id = p_site_id)
  ) x
  where x.on_hand <= x.reorder_point
  order by x.code, x.name, x.variant_id nulls first
$function$
