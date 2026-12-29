-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_order_to_answer(p_sales_order_id uuid)
 RETURNS remote_orders
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  r public.remote_orders := public.remote_order_mine(p_sales_order_id);
begin
  perform public.customer_order_actor(r.workspace_id);
  if r.side <> 'seller' or r.state <> 'open' then
    perform public.refuse('DKR22', jsonb_build_object('state', r.state), 'this order was answered or taken back');
  end if;
  return r;
end;
$function$
