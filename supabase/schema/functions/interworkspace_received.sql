-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_received(p_workspace_id uuid, p_id uuid, OUT me uuid, OUT found_order interworkspace_orders)
 RETURNS record
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform public.interworkspace_writer(p_workspace_id);
  select * into found_order from public.interworkspace_orders o
   where o.id = p_id and p_workspace_id = case when o.origin = 'purchase_order' then o.workspace_id else o.buyer_workspace_id end;
  if found_order.id is null then raise exception 'unknown proposal' using errcode = 'DKQ01'; end if;
  me := case when found_order.origin = 'purchase_order' then (public.customer_order_actor(p_workspace_id)).id
             else public.purchase_order_actor(p_workspace_id) end;
  perform public.business_link_pair_lock(found_order.workspace_id, found_order.buyer_workspace_id);
  select * into found_order from public.interworkspace_orders o where o.id = p_id for update;
end;
$function$
