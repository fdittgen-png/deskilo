-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_movements_page_v1(p_workspace_id uuid, p_item_id uuid DEFAULT NULL::uuid, p_location_id uuid DEFAULT NULL::uuid, p_limit integer DEFAULT 50, p_after jsonb DEFAULT NULL::jsonb, p_movement_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_at timestamptz; v_id uuid;
  v_rows jsonb; v_n int; v_last jsonb; v_cost boolean;
begin
  perform public.stock_page_reader(p_workspace_id, p_limit);
  v_cost := public.stock_sees_cost(p_workspace_id);
  if p_after is not null then
    begin
      if p_after->>'version' is distinct from '1' then raise exception 'invalid cursor' using errcode = 'DKG09'; end if;
      v_at := (p_after->>'occurred_at')::timestamptz;
      v_id := (p_after->>'id')::uuid;
      if v_at is null or v_id is null then raise exception 'invalid cursor' using errcode = 'DKG09'; end if;
    -- a cursor whose date or id is no date or id: the one thing these two casts can raise
    exception when data_exception then
      raise exception 'invalid cursor' using errcode = 'DKG09';
    end;
  end if;
  with page as (
    select m.id, m.item_id, m.variant_id, s.name as item_name, s.inventory_unit as unit, m.lot_id, t.lot_code,
           m.from_location_id, lf.code as from_code, m.to_location_id, lt.code as to_code,
           m.quantity, m.entered_quantity, m.entered_unit, m.occurred_at, m.reason, m.unit_cost,
           m.actor_member_id, m.receipt_line_id, m.purchase_line_id, m.event_id, m.invoice_id, m.loss_cause, m.loss_note
      from public.stock_movements m
      join public.services s on s.id = m.item_id
      join public.stock_locations lf on lf.id = m.from_location_id
      join public.stock_locations lt on lt.id = m.to_location_id
      left join public.stock_lots t on t.id = m.lot_id
     where m.workspace_id = p_workspace_id
       and (p_movement_id is null or m.id = p_movement_id)
       and (p_item_id is null or m.item_id = p_item_id)
       and (p_location_id is null or p_location_id in (m.from_location_id, m.to_location_id))
       and (p_after is null or (m.occurred_at, m.id) < (v_at, v_id))
     order by m.occurred_at desc, m.id desc
     limit p_limit + 1)
  select count(*), coalesce(jsonb_agg(jsonb_build_object(
           'workspace_id', p_workspace_id, 'id', id, 'item_id', item_id, 'item_name', item_name,
           'variant_id', variant_id, 'variant_label', public.stock_variant_label(variant_id),
           'lot_id', lot_id, 'lot_code', lot_code,
           'from_location_id', from_location_id, 'from_location_code', from_code,
           'to_location_id', to_location_id, 'to_location_code', to_code,
           'quantity', quantity::text, 'unit', unit,
           'entered_quantity', entered_quantity::text, 'entered_unit', entered_unit,
           'occurred_at', occurred_at, 'reason', reason,
           'unit_cost', case when v_cost then unit_cost::text end, 'actor_member_id', actor_member_id,
           'receipt_line_id', case when v_cost then receipt_line_id end,
           'purchase_line_id', case when v_cost then purchase_line_id end,
           'event_id', event_id, 'invoice_id', invoice_id)
           -- the cause and the note of a loss, on the movements that have them: a row without them is the row it was
           || jsonb_strip_nulls(jsonb_build_object('loss_cause', loss_cause, 'loss_note', loss_note))
           order by occurred_at desc, id desc), '[]'::jsonb)
    into v_n, v_rows from page;
  if v_n > p_limit then
    v_rows := v_rows - p_limit;
    v_last := v_rows -> (p_limit - 1);
    return jsonb_build_object('rows', v_rows, 'complete', false, 'next', jsonb_build_object(
      'version', 1, 'occurred_at', v_last -> 'occurred_at', 'id', v_last -> 'id'));
  end if;
  return jsonb_build_object('rows', v_rows, 'complete', true, 'next', null);
end;
$function$
