-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_line_moves(p_op text, p_old purchase_order_lines, p_new purchase_order_lines)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_order uuid := coalesce(p_new.order_id, p_old.order_id);
  -- rejected goods arrived too: the receipt counts them against the quantity ordered
  v_arrived numeric := p_old.received_quantity + p_old.rejected_quantity;
  v_other_thing boolean := p_op = 'DELETE' or (p_new.service_id, p_new.variant_id, p_new.description, p_new.unit) is distinct from (p_old.service_id, p_old.variant_id, p_old.description, p_old.unit);
  v_bill text;
begin
  if not public.interworkspace_door(v_order)
     or not exists (select 1 from public.purchase_orders o where o.id = v_order and o.state in ('sent', 'partly_received') and o.closed_at is null)
     or p_op = 'INSERT' and (p_new.received_quantity <> 0 or p_new.rejected_quantity <> 0)
     or p_op = 'UPDATE' and (p_new.workspace_id, p_new.order_id, p_new.line_no, p_new.received_quantity, p_new.rejected_quantity)
        is distinct from (p_old.workspace_id, p_old.order_id, p_old.line_no, p_old.received_quantity, p_old.rejected_quantity) then
    return false;
  end if;
  if p_op = 'INSERT' then return true; end if;
  if v_arrived > 0 and (v_other_thing or p_new.quantity < v_arrived - p_old.replaced_quantity) then
    raise exception 'line % was received', p_old.line_no using errcode = 'DKQ19',
      detail = jsonb_build_object('reason', 'received', 'line', p_old.line_no)::text;
  end if;
  v_bill := public.purchase_order_line_bill(p_old.order_id, p_old.line_no);
  if v_bill is not null and (v_other_thing or p_new.quantity < p_old.quantity
       or (p_new.unit_price_cents, p_new.price_gross, p_new.vat_rate_percent) is distinct from (p_old.unit_price_cents, p_old.price_gross, p_old.vat_rate_percent)) then
    raise exception 'line % is billed', p_old.line_no using errcode = 'DKQ19',
      detail = jsonb_build_object('reason', 'billed', 'line', p_old.line_no, 'bill', v_bill)::text;
  end if;
  return true;
end;
$function$
