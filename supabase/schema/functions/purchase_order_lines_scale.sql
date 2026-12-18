-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_order_lines_scale()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if (scale(new.quantity) > 6 and (tg_op = 'INSERT' or new.quantity is distinct from old.quantity))
     or (scale(new.received_quantity) > 6
         and (tg_op = 'INSERT' or new.received_quantity is distinct from old.received_quantity))
     or (scale(new.rejected_quantity) > 6
         and (tg_op = 'INSERT' or new.rejected_quantity is distinct from old.rejected_quantity)) then
    perform public.refuse('DKX12', jsonb_build_object('line_no', new.line_no, 'problem', 'scale'),
      format('line %s has a quantity with more than six decimals', new.line_no));
  end if;
  return new;
end;
$function$
