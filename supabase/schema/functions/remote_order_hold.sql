-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_order_hold(p_workspace_id uuid, p_sales_order_id uuid, p_purchase_order_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  r public.remote_orders;
begin
  select * into r from public.remote_orders o where o.workspace_id = p_workspace_id and o.state in ('sending', 'received', 'withdrawing', 'open')
     and (o.sales_order_id = p_sales_order_id or o.purchase_order_id = p_purchase_order_id);
  if r.id is null or current_setting('deskilo.remote_order', true) = r.id::text then return; end if;
  perform 1 from public.remote_business_links l where l.link_id = r.link_id for update;
  select * into r from public.remote_orders o where o.id = r.id;
  if r.state in ('sending', 'received', 'withdrawing', 'open') then
    perform public.refuse('DKR19', jsonb_build_object('state', r.state), 'this order is under way with a business on another server');
  end if;
end;
$function$
