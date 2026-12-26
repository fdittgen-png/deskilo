-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_record(p_workspace_id uuid, p_item_id uuid, p_lot_id uuid, p_from uuid, p_to uuid, p_quantity numeric, p_entered_unit text, p_entered_quantity numeric, p_occurred_at timestamp with time zone, p_reason text, p_actor uuid, p_request_id uuid, p_line_no integer, p_part integer, p_links jsonb, p_variant_id uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
  v_cost numeric;
  v_num bigint;
  v_den bigint;
begin
  if p_lot_id is not null then
    select total_cost_minor::numeric / quantity_received into v_cost
      from public.stock_lots where id = p_lot_id and cost_state = 'known';
  end if;
  select f.num, f.den into v_num, v_den from public.stock_unit_factor(p_item_id, p_entered_unit) f;
  insert into public.stock_movements
    (workspace_id, item_id, variant_id, lot_id, from_location_id, to_location_id, quantity,
     entered_unit, entered_quantity, occurred_at, reason, unit_cost, actor_member_id,
     request_id, line_no, part, receipt_line_id, purchase_line_id, event_id, invoice_id, counter_receipt_id, counter_line_id, invoice_line_id, composition_id,
     entered_factor_num, entered_factor_den, loss_cause, loss_note)
  values
    (p_workspace_id, p_item_id, p_variant_id, p_lot_id, p_from, p_to, p_quantity,
     p_entered_unit, p_entered_quantity, p_occurred_at, p_reason, v_cost, p_actor,
     p_request_id, p_line_no, p_part,
     nullif(p_links ->> 'receipt_line_id', '')::uuid, nullif(p_links ->> 'purchase_line_id', '')::uuid,
     nullif(p_links ->> 'event_id', '')::uuid, nullif(p_links ->> 'invoice_id', '')::uuid, nullif(p_links ->> 'counter_receipt_id', '')::uuid, nullif(p_links ->> 'counter_line_id', '')::uuid, nullif(p_links ->> 'invoice_line_id', '')::uuid, nullif(p_links ->> 'composition_id', '')::uuid,
     v_num, v_den,
     -- why the goods were lost, and the note beside it: facts of a loss, written by the loss command alone
     case when p_reason = 'loss' then nullif(p_links ->> 'loss_cause', '') end,
     case when p_reason = 'loss' then nullif(p_links ->> 'loss_note', '') end)
  returning id into v_id;
  return v_id;
end;
$function$
