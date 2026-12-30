-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_goods_short_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if public.mcp_is_delegated()
     or not exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active')
     or not (public.has_permission(p_workspace_id, 'viewStock') or public.has_permission(p_workspace_id, 'manageStock')
             or public.has_permission(p_workspace_id, 'approveStockAdjustments') or public.has_permission(p_workspace_id, 'issueInvoices')) then
    raise exception 'not allowed to read the goods to be counted' using errcode = 'DKN01';
  end if;
  return jsonb_build_object('goods', coalesce((
    select jsonb_agg(jsonb_build_object('id', g.id, 'receipt_id', g.receipt_id, 'number', r.number, 'sold_at', r.finalized_at,
             'item_id', g.item_id, 'item_name', i.name, 'variant_id', g.variant_id, 'lot_id', g.lot_id, 'lot_code', l.lot_code, 'piece', g.piece,
             'location_id', g.location_id, 'location_name', p.name, 'direction', g.direction, 'quantity', trim_scale(g.quantity)::text,
             'unit', g.unit, 'reason', g.reason) order by r.finalized_at, g.id)
      from public.counter_goods_short g
      join public.counter_receipts r on r.id = g.receipt_id
      join public.services i on i.id = g.item_id
      left join public.stock_lots l on l.id = g.lot_id
      left join public.stock_locations p on p.id = g.location_id
     where g.workspace_id = p_workspace_id
       and not exists (select 1 from public.stock_counts c
                        where c.workspace_id = g.workspace_id and c.item_id = g.item_id and c.location_id = g.location_id
                          and c.variant_id is not distinct from g.variant_id and (g.lot_id is null or c.lot_id is null or c.lot_id = g.lot_id)
                          and c.state in ('recorded', 'applied') and c.created_datetime > g.created_datetime -- real time: counted after the sale, whatever day the business plays
                       )), '[]'::jsonb));
end;
$function$
