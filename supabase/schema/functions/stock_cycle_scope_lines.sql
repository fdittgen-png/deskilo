-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_cycle_scope_lines(p_plan_id uuid)
 RETURNS TABLE(item_id uuid, variant_id uuid, lot_id uuid, location_id uuid)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  p public.stock_count_plans;
  v_threshold bigint;
begin
  select * into p from public.stock_count_plans where id = p_plan_id;
  if p.id is null then return; end if;
  v_threshold := coalesce(p.high_value_minor,
    (public.setting_value(p.workspace_id, 'stock.cycle_count_high_value_minor') #>> '{}')::bigint);
  return query
    select b.item_id, b.variant_id, b.lot_id, b.location_id
      from public.stock_balances b
      join public.stock_locations l on l.id = b.location_id and l.active
      join public.stock_location_kinds k on k.key = l.kind and not k.virtual
      left join public.stock_lots lo on lo.id = b.lot_id
     where b.workspace_id = p.workspace_id and b.quantity <> 0
       and (case p.scope_kind
              when 'places' then b.location_id in (select x.location_id from public.stock_cycle_places(p.workspace_id, p.location_ids) x)
              when 'items' then b.item_id = any (p.item_ids)
              else coalesce(b.quantity * lo.total_cost_minor / nullif(lo.quantity_received, 0), 0) >= v_threshold end)
     order by b.item_id, b.variant_id nulls first, b.lot_id nulls first, b.location_id;
end;
$function$
