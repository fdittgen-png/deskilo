-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_take_sales_order()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  update public.interworkspace_orders set sales_order_id = new.id
   where workspace_id = new.workspace_id and quote_id = new.origin_quote_id and state = 'linked' and sales_order_id is null;
  return null;
end;
$function$
