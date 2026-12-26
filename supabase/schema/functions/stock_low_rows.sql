-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_low_rows(p_workspace_id uuid, p_site_id uuid)
 RETURNS TABLE(point_id uuid, item_id uuid, item_name text, unit text, variant_id uuid, site_id uuid, site_code text, on_hand numeric, reorder_point numeric, proposed numeric, since timestamp with time zone, on_order numeric, in_drafts numeric, promised numeric, projected numeric, all_places boolean, unread integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with point as (
    -- the points of the item are counted over every site, whichever is asked for: they share one set of orders
    select r.*, count(*) over (partition by r.item_id) > 1 as shared
      from public.stock_reorder_points r
     where r.workspace_id = p_workspace_id and r.active
       and not exists (select 1 from public.item_composition_in_use(r.item_id, r.variant_id))
  ), held as materialized (
    select p.*, s.name as item_name, s.inventory_unit, l.code,
           public.stock_site_on_hand(p.workspace_id, p.item_id, p.variant_id, p.site_id) as on_hand,
           coalesce(o.on_order, 0) as on_order, coalesce(o.in_drafts, 0) as in_drafts,
           coalesce(o.promised, 0) as promised, coalesce(o.unread, 0) as unread
      from point p
      join public.services s on s.id = p.item_id
      join public.stock_locations l on l.id = p.site_id
      left join public.stock_outlook(p_workspace_id) o on o.item_id = p.item_id
     where p_site_id is null or p.site_id = p_site_id
  ), ahead as (
    -- no order says which site it is for: with several points nothing is projected
    select h.*, case when h.shared then h.on_hand else h.on_hand + h.on_order - h.promised end as projected
      from held h
  )
  select a.id, a.item_id, a.item_name, a.inventory_unit, a.variant_id, a.site_id, a.code, a.on_hand, a.reorder_point,
         case when a.reorder_quantity is not null
                then case when a.projected <= a.reorder_point then a.reorder_quantity else 0 end
              when a.target_quantity is not null then greatest(a.target_quantity - a.projected, 0) end,
         (select e.created_at from public.events e
           where e.workspace_id = a.workspace_id and e.type = 'stock_low'
             and e.payload ->> 'point' = a.id::text and not (e.payload ? 'ended')
           order by e.created_at limit 1),
         a.on_order, a.in_drafts, a.promised, a.projected, a.shared, a.unread
    from ahead a
   where a.on_hand <= a.reorder_point or a.projected <= a.reorder_point
   order by a.code, a.item_name, a.variant_id nulls first;
$function$
