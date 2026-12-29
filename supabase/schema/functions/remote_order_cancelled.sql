-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_order_cancelled()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform public.remote_order_check(o.id, 'cancelled_here') from public.remote_orders o
   where o.workspace_id = new.workspace_id and new.id in (o.purchase_order_id, o.sales_order_id) and o.state = 'confirmed';
  return null;
end;
$function$
