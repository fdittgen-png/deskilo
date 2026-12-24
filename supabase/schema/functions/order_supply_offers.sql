-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.order_supply_offers(p_workspace_id uuid, p_item_id uuid, p_variant_id uuid, p_needed numeric, p_wanted_on date)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with article as (
    select m.id, m.supplier_id, s.name as supplier_name, m.article_ref, m.preferred, m.net_price_cents, m.price_currency,
           m.min_order_quantity, m.order_multiple, coalesce(eff.unit, i.inventory_unit) as unit,
           -- whole purchase units; an article's unit is always one of its item's, so it can be converted
           case when eff.unit is null then p_needed else ceil(p_needed * f.den / f.num) end as quantity,
           public.workspace_today(p_workspace_id)
             + coalesce(m.lead_days, case when public.feature_effective(p_workspace_id, 'supplierContacts') then s.order_lead_days end)
             as arrives_on
      from public.supplier_item_mappings m
      join public.suppliers s on s.id = m.supplier_id and s.workspace_id = m.workspace_id and s.status = 'active'
      join public.services i on i.id = m.item_id and i.workspace_id = m.workspace_id
     cross join lateral (select public.supplier_mapping_unit(p_workspace_id, i.id, m.purchase_unit) as unit) eff
      left join lateral public.unit_factor(p_workspace_id, i.id, eff.unit, i.inventory_unit) f on true
     where m.workspace_id = p_workspace_id and m.item_id = p_item_id and m.active
       and (p_variant_id is null or m.variant_id is null or m.variant_id = p_variant_id)
  ), ordered as (
    -- at least the article's minimum, then up to its next whole multiple, as the purchase draft does it
    select a.*, case when a.order_multiple is null then greatest(a.quantity, a.min_order_quantity)
                     else ceil(greatest(a.quantity, a.min_order_quantity) / a.order_multiple) * a.order_multiple end as buy
      from article a
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'mapping_id', o.id, 'supplier_id', o.supplier_id, 'supplier_name', o.supplier_name, 'article_ref', o.article_ref,
           'preferred', o.preferred, 'quantity', trim_scale(o.buy)::text, 'purchase_unit', o.unit,
           'unit_price_cents', o.net_price_cents, 'total_cents', round(o.buy * o.net_price_cents)::bigint,
           'currency', upper(o.price_currency), 'arrives_on', o.arrives_on, 'days_late', o.arrives_on - p_wanted_on)
           order by o.preferred desc, o.arrives_on nulls last, o.supplier_name, o.article_ref, o.id), '[]'::jsonb)
    from ordered o;
$function$
