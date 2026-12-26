-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_documents_order_lines()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if new.kind = 'bill' and new.purchase_order_id is not null and new.state in ('pending', 'approved')
     and (tg_op = 'INSERT' or old.state not in ('pending', 'approved') or old.purchase_order_id is distinct from new.purchase_order_id) then
    perform 1 from public.purchase_orders o where o.id = new.purchase_order_id for update;
    new.order_lines_to := coalesce((select max(l.line_no) from public.purchase_order_lines l where l.order_id = new.purchase_order_id), 0);
  end if;
  return new;
end;
$function$
