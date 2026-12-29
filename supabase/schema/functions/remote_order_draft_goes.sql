-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_order_draft_goes(p_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform set_config('deskilo.remote_order', p_id::text, true);
  perform public.discard_customer_order_draft_core(o.workspace_id, o.acted_by, o.sales_order_id) from public.remote_orders o where o.id = p_id and o.sales_order_id is not null;
  perform set_config('deskilo.remote_order', '', true);
end;
$function$
