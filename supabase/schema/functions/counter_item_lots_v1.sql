-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_item_lots_v1(p_workspace_id uuid, p_item_id uuid, p_till_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_unit text;
  v_place uuid;
  v_today date := public.workspace_today(p_workspace_id);
begin
  perform public.command_actor(p_workspace_id, 'issueInvoices', 'counterReceipts', 'not allowed to work the counter',
    'counter receipts are off in this business', 'DKG01');
  select s.inventory_unit into v_unit from public.services s
   where s.id = p_item_id and s.workspace_id = p_workspace_id and s.active;
  if v_unit is null then
    perform public.refuse('DKL02', '{"reason": "item"}'::jsonb, 'no such item for sale in this business');
  end if;
  if p_till_id is not null and not exists (select 1 from public.counter_tills t where t.id = p_till_id and t.workspace_id = p_workspace_id) then
    raise exception 'not a till of this business' using errcode = 'DKL12', detail = jsonb_build_object('reason', 'till_unknown')::text;
  end if;
  v_place := public.counter_selling_place(p_workspace_id, p_till_id);
  return jsonb_build_object('unit', v_unit, 'lots', coalesce((
    select jsonb_agg(jsonb_build_object(
             'lot_id', g.id,
             'code', g.code,
             'expires_on', g.expires_on,
             'expired', g.expires_on is not null and g.expires_on < v_today,
             'quantity', trim_scale(g.quantity)::text)
           order by g.expires_on nulls last, g.lot_code, g.id)
      from (select lot.id, lot.lot_code, lot.expires_on, coalesce(nullif(lot.lot_code, ''), lot.label_code, '') as code,
                   sum(b.quantity) as quantity
              from public.stock_balances b
              join public.stock_lots lot on lot.id = b.lot_id and lot.workspace_id = p_workspace_id
             where b.workspace_id = p_workspace_id and b.item_id = p_item_id and b.quantity > 0
               and b.location_id in (select t.id from public.stock_place_tree(p_workspace_id, v_place) t)
             group by lot.id, lot.lot_code, lot.expires_on, lot.label_code) g), '[]'::jsonb));
end
$function$
