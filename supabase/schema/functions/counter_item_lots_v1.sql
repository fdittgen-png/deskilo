-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_item_lots_v1(p_workspace_id uuid, p_item_id uuid)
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
  select l.id into v_place from public.stock_locations l where l.workspace_id = p_workspace_id and l.code = 'MAIN';
  return jsonb_build_object('unit', v_unit, 'lots', coalesce((
    select jsonb_agg(jsonb_build_object(
             'lot_id', lot.id,
             'code', coalesce(nullif(lot.lot_code, ''), lot.label_code, ''),
             'expires_on', lot.expires_on,
             'expired', lot.expires_on is not null and lot.expires_on < v_today,
             'quantity', trim_scale(b.quantity)::text)
           order by lot.expires_on nulls last, lot.lot_code, lot.id)
      from public.stock_balances b
      join public.stock_lots lot on lot.id = b.lot_id and lot.workspace_id = p_workspace_id
     where b.workspace_id = p_workspace_id and b.item_id = p_item_id and b.location_id = v_place and b.quantity > 0), '[]'::jsonb));
end
$function$
