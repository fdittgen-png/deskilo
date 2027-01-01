-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_trace_one(p_workspace_id uuid, p_movement_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  m public.stock_movements;
  l public.stock_lots;
  v_cost boolean := public.stock_sees_cost(p_workspace_id);
begin
  select * into m from public.stock_movements where id = p_movement_id and workspace_id = p_workspace_id;
  if m.id is null then
    raise exception 'unknown movement' using errcode = 'DKG07';
  end if;
  select * into l from public.stock_lots where id = m.lot_id and workspace_id = p_workspace_id;
  return jsonb_build_object(
    'movement', jsonb_build_object(
      'movement_id', m.id, 'item_id', m.item_id, 'variant_id', m.variant_id, 'lot_id', m.lot_id,
      'from_location_id', m.from_location_id, 'to_location_id', m.to_location_id,
      'quantity', m.quantity::text, 'entered_unit', m.entered_unit,
      'entered_quantity', m.entered_quantity::text, 'occurred_at', m.occurred_at,
      'reason', m.reason, 'request_id', m.request_id),
    'lot', case when l.id is null then null else jsonb_build_object(
      'lot_id', l.id, 'lot_code', l.lot_code, 'expires_on', l.expires_on,
      'quantity_received', l.quantity_received::text,
      -- the cost of goods is finance data: not shown is `unavailable`, never zero
      'cost', case
        when not v_cost then jsonb_build_object('state', 'unavailable')
        when l.cost_state = 'unknown' then jsonb_build_object('state', 'unknown')
        else jsonb_build_object('state', 'known', 'total_cost_minor', l.total_cost_minor,
               -- how much of it is VAT the business cannot deduct
               'vat_minor', (select coalesce(sum(c.amount_minor), 0) from public.stock_lot_vat_changes c where c.lot_id = l.id),
               -- and how much the supplier took off the price afterwards
               'price_credit_minor', (select -coalesce(sum(c.price_minor), 0) from public.stock_lot_vat_changes c where c.lot_id = l.id),
               'source_currency', l.source_currency, 'source_rate', l.source_rate::text) end) end,
    'purchase', public.stock_trace_purchase(p_workspace_id, m.id, m.receipt_line_id));
end;
$function$
