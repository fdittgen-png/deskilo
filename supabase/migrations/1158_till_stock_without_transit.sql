-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (a till key's stock counts what can be sold: goods in transit no longer count)
--
-- #4812 -- the stock a till key shows counted every place that is not the server's, the road between sites included, so
-- a mug on its way to another site was a mug on the shelf. It now counts the business's places only, without the road.

-- restates 1010
create or replace function public.counter_till_stock_v1(p_workspace_id uuid, p_till_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $fn$
begin
  perform public.command_actor(p_workspace_id, 'issueInvoices', 'counterStockOnKeys',
    'only who sells in this business reads the stock at the till', 'the stock is not shown at the till in this business');
  if p_till_id is not null and not exists (select 1 from public.counter_tills t where t.workspace_id = p_workspace_id and t.id = p_till_id) then
    perform public.refuse('DKL02', '{"reason": "till"}'::jsonb, 'no such till in this business');
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('item_id', s.id, 'quantity', coalesce(b.quantity, 0), 'unit', s.inventory_unit) order by s.id)
      from public.services s
      left join lateral (
        select sum(x.quantity) as quantity
          from public.stock_balances x
          join public.stock_locations l on l.id = x.location_id
          join public.stock_location_kinds k on k.key = l.kind
         where x.workspace_id = s.workspace_id and x.item_id = s.id and not k.virtual
           -- #4812: goods on the road between sites are on no shelf to sell
           and l.kind <> 'in_transit') b on true
     where s.workspace_id = p_workspace_id and s.active and s.stockable and public.item_till_shows_stock(s)), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.counter_till_stock_v1(uuid, uuid) from public, anon;
grant execute on function public.counter_till_stock_v1(uuid, uuid) to authenticated;

select public.set_deskilo_schema_version(1158);
