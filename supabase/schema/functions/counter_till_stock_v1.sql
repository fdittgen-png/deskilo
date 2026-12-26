-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_till_stock_v1(p_workspace_id uuid, p_till_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform public.command_actor(p_workspace_id, 'issueInvoices', 'counterStockOnKeys',
    'only who sells in this business reads the stock at the till', 'the stock is not shown at the till in this business');
  if p_till_id is not null and not exists (select 1 from public.counter_tills t where t.workspace_id = p_workspace_id and t.id = p_till_id) then
    perform public.refuse('DKL02', '{"reason": "till"}'::jsonb, 'no such till in this business');
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('item_id', s.id, 'quantity', case when m.composed then m.enough else coalesce(b.quantity, 0) end, 'unit', s.inventory_unit) order by s.id)
      from public.services s
      left join lateral (
        select sum(x.quantity) as quantity
          from public.stock_balances x
          join public.stock_locations l on l.id = x.location_id
          join public.stock_location_kinds k on k.key = l.kind
         where x.workspace_id = s.workspace_id and x.item_id = s.id and not k.virtual
           -- #4812: goods on the road between sites are on no shelf to sell
           and l.kind <> 'in_transit') b on true
      -- a composed item has no stock: the key says how many can be made, and nothing when that cannot be said
      cross join lateral (select public.item_is_composed(s.id) as composed, case when public.item_is_composed(s.id)
        and exists (select 1 from public.item_composition_in_use(s.id, null)) then public.item_enough_for(s.id, null) end as enough) m
     where s.workspace_id = p_workspace_id and s.active
       and (not m.composed or m.enough is not null) and s.stockable and public.item_till_shows_stock(s)), '[]'::jsonb);
end;
$function$
