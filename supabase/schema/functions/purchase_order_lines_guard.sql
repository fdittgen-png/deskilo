-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_order_lines_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_state text;
  v_closed boolean;
  v_arrived numeric;
  v_other_thing boolean;
  v_bill text;
begin
  select o.state, o.closed_at is not null into v_state, v_closed from public.purchase_orders o
   where o.id = coalesce(new.order_id, old.order_id);
  if v_state is null or v_state = 'draft' then return coalesce(new, old); end if;
  -- After the draft, only what was received moves (the goods receipt).
  if tg_op = 'UPDATE'
     and (new.order_id, new.line_no, new.service_id, new.description, new.quantity, new.unit,
          new.unit_price_cents, new.vat_rate_percent)
         is not distinct from
         (old.order_id, old.line_no, old.service_id, old.description, old.quantity, old.unit,
          old.unit_price_cents, old.vat_rate_percent) then
    return new;
  end if;
  if not public.interworkspace_door(coalesce(new.order_id, old.order_id)) or v_state not in ('sent', 'partly_received') or v_closed
     or tg_op = 'INSERT' and (new.received_quantity <> 0 or new.rejected_quantity <> 0)
     or tg_op = 'UPDATE' and (new.workspace_id, new.order_id, new.line_no, new.received_quantity, new.rejected_quantity)
        is distinct from (old.workspace_id, old.order_id, old.line_no, old.received_quantity, old.rejected_quantity) then
    raise exception 'the lines of a sent purchase order are frozen';
  end if;
  if tg_op = 'INSERT' then return new; end if;
  -- rejected goods arrived too: the receipt counts them against the quantity ordered
  v_arrived := old.received_quantity + old.rejected_quantity;
  v_other_thing := tg_op = 'DELETE' or (new.service_id, new.description, new.unit) is distinct from (old.service_id, old.description, old.unit);
  if v_arrived > 0 and (v_other_thing or new.quantity < v_arrived) then
    raise exception 'line % was received', old.line_no using errcode = 'DKQ19',
      detail = jsonb_build_object('reason', 'received', 'line', old.line_no)::text;
  end if;
  v_bill := public.purchase_order_line_bill(old.order_id, old.line_no);
  if v_bill is not null and (v_other_thing or new.quantity < old.quantity
       or (new.unit_price_cents, new.vat_rate_percent) is distinct from (old.unit_price_cents, old.vat_rate_percent)) then
    raise exception 'line % is billed', old.line_no using errcode = 'DKQ19',
      detail = jsonb_build_object('reason', 'billed', 'line', old.line_no, 'bill', v_bill)::text;
  end if;
  return coalesce(new, old);
end;
$function$
