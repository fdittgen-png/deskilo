-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_order_lines_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_state text;
begin
  select o.state into v_state from public.purchase_orders o
   where o.id = coalesce(new.order_id, old.order_id);
  if v_state is null or v_state = 'draft' then return coalesce(new, old); end if;
  -- After the draft, only what was received moves (the goods receipt).
  if tg_op = 'UPDATE'
     and (new.order_id, new.line_no, new.service_id, new.variant_id, new.description, new.quantity, new.unit,
          new.unit_price_cents, new.price_gross, new.vat_rate_percent)
         is not distinct from
         (old.order_id, old.line_no, old.service_id, old.variant_id, old.description, old.quantity, old.unit,
          old.unit_price_cents, old.price_gross, old.vat_rate_percent) then
    return new;
  end if;
  if public.interworkspace_line_moves(tg_op, old, new) then return coalesce(new, old); end if;
  raise exception 'the lines of a sent purchase order are frozen' using errcode = 'DKG32',
    detail = jsonb_build_object('reason', 'not_draft', 'state', v_state)::text;
end;
$function$
