-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_counter(p_row take_on_rows)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  m public.stock_movements;
begin
  select * into m from public.stock_movements where id = p_row.record_id;
  return (public.stock_move_v1(p_row.workspace_id, md5(p_row.id::text || ':back:' || m.id::text)::uuid,
    jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('item_id', m.item_id, 'variant_id', m.variant_id, 'lot_id', m.lot_id,
      'quantity', trim_scale(m.quantity)::text, 'from', m.to_location_id, 'to', m.from_location_id,
      -- a day somebody gave the lot since does not keep the goods here
      'expired_ack', true))),
    'opening') #>> '{movements,0,id}')::uuid;
end;
$function$
