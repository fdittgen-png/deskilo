-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_write_stock(p_row take_on_rows)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  w constant uuid := p_row.workspace_id;
  d jsonb := p_row.data;
  v_item record;
  v_place uuid := public.take_on_place(w, d ->> 'place', 'place');
  v_quantity numeric := public.take_on_decimal(d ->> 'quantity', 'quantity', 6);
  v_cost numeric := public.take_on_decimal(d ->> 'unit_cost', 'unit_cost', 6);
begin
  if v_place is null or v_quantity is null then
    perform public.refuse('DKG11', jsonb_build_object('field', case when v_place is null then 'place' else 'quantity' end, 'reason', 'missing'),
      'an opening needs a place and a quantity');
  end if;
  select * into v_item from public.take_on_item(w, d ->> 'item');
  -- held as the writer holds it: an opening typed at this moment is seen by the next question, or waits for this one
  perform 1 from public.services where id = v_item.item_id and workspace_id = w for update;
  -- what came in and went out again under the same reason was taken back, and may be brought anew
  if (select sum(case when m.to_location_id = v_place then m.quantity else -m.quantity end)
        from public.stock_movements m
       where m.workspace_id = w and m.item_id = v_item.item_id and m.variant_id is not distinct from v_item.variant_id
         and m.reason = 'opening' and v_place in (m.from_location_id, m.to_location_id)) > 0 then
    perform public.refuse('DKG11', '{"field": "place", "reason": "opening_exists"}'::jsonb,
      'this item has its opening at this place already');
  end if;
  return (public.stock_move_v1(w, public.take_on_request(p_row), jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
    'item_id', v_item.item_id, 'variant_id', v_item.variant_id, 'quantity', v_quantity::text,
    'unit', nullif(btrim(d ->> 'unit'), ''), 'from', public.stock_place(w, 'opening'), 'to', v_place,
    'new_lot', jsonb_build_object('code', nullif(btrim(d ->> 'lot'), '')) || case
      when v_cost is null then '{"cost_state": "unknown"}'::jsonb
      -- rounded here, once: a lot holds the cost of all of it, not of one piece
      else jsonb_build_object('total_cost_minor',
             round(v_cost * v_quantity * 10::numeric ^ public.take_on_money_digits(w))::bigint::text) end))),
    'opening') #>> '{movements,0,id}')::uuid;
end;
$function$
