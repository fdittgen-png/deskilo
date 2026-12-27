-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_purchase_sent()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform public.interworkspace_tell_shipment(o.id) from public.interworkspace_orders o where o.purchase_order_id = new.id and o.state = 'linked';
  return null;
end;
$function$
