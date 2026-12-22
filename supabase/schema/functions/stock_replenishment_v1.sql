-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_replenishment_v1(p_workspace_id uuid, p_site_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.stock_reorder_reader(p_workspace_id);
  return (
    with l as (
      select r.point_id, r.item_id, r.item_name, r.unit, r.variant_id, r.site_id, r.site_code,
             m.supplier_id, m.article_ref, eff.unit as purchase_unit,
             case when m.id is null then null
                  when eff.unit is null or f.num is null then r.proposed
                  else ceil(r.proposed * f.den / f.num) end as quantity,
             r.proposed as inventory_quantity,
             jsonb_build_object('on_hand', r.on_hand::text, 'on_order', r.on_order::text, 'in_drafts', r.in_drafts::text,
               'promised', r.promised::text, 'projected', r.projected::text, 'all_places', r.all_places,
               'unread', r.unread) as figures
        from public.stock_low_rows(p_workspace_id, p_site_id) r
        left join lateral (
          select mm.* from public.supplier_item_mappings mm
           where mm.workspace_id = p_workspace_id and mm.item_id = r.item_id and mm.preferred and mm.active
             and (mm.variant_id is null or mm.variant_id = r.variant_id)
           order by (mm.variant_id is not null) desc limit 1) m on true
        left join lateral (select public.supplier_mapping_unit(p_workspace_id, r.item_id, m.purchase_unit) as unit) eff on true
        left join lateral (select x.num, x.den from public.unit_factor(p_workspace_id, r.item_id, eff.unit, r.unit) x) f on true
    )
    select jsonb_build_object(
      'groups', coalesce((
        select jsonb_agg(t.g order by t.g ->> 'supplier_name') from (
          select jsonb_build_object('supplier_id', l.supplier_id, 'supplier_name', s.name,
                   'lines', jsonb_agg(jsonb_build_object(
                     'point_id', l.point_id, 'item_id', l.item_id, 'item_name', l.item_name, 'variant_id', l.variant_id,
                     'site_id', l.site_id, 'site_code', l.site_code, 'article_ref', l.article_ref,
                     'purchase_unit', coalesce(l.purchase_unit, l.unit), 'quantity', l.quantity::text,
                     'inventory_quantity', l.inventory_quantity::text) || l.figures order by l.site_code, l.item_name)) as g
            from l join public.suppliers s on s.id = l.supplier_id
           where l.supplier_id is not null and coalesce(l.inventory_quantity, 0) > 0 group by l.supplier_id, s.name) t), '[]'::jsonb),
      'no_supplier', coalesce((
        select jsonb_agg(jsonb_build_object(
                 'point_id', l.point_id, 'item_id', l.item_id, 'item_name', l.item_name, 'variant_id', l.variant_id,
                 'site_id', l.site_id, 'site_code', l.site_code, 'unit', l.unit,
                 'inventory_quantity', l.inventory_quantity::text) || l.figures order by l.site_code, l.item_name)
          from l where l.supplier_id is null and coalesce(l.inventory_quantity, 0) > 0), '[]'::jsonb),
      -- low, yet nothing is left to propose because an order already brings it: listed apart, so an app that does not
      -- know the key shows no line of nothing
      'on_its_way', coalesce((
        select jsonb_agg(jsonb_build_object(
                 'point_id', l.point_id, 'item_id', l.item_id, 'item_name', l.item_name, 'variant_id', l.variant_id,
                 'site_id', l.site_id, 'site_code', l.site_code, 'unit', l.unit) || l.figures
                 order by l.site_code, l.item_name)
          from l where l.inventory_quantity = 0 and (l.figures ->> 'on_order')::numeric > 0), '[]'::jsonb))
  );
end;
$function$
