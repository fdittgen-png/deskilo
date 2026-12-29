-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_order_mine(p_document_id uuid)
 RETURNS remote_orders
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  r public.remote_orders;
begin
  select * into r from public.remote_orders o where p_document_id in (o.purchase_order_id, o.sales_order_id)
   order by o.state in ('sending', 'received', 'confirmed', 'withdrawing', 'open') desc, o.created_datetime desc, o.id limit 1;
  if r.id is null or not public.is_member_of(r.workspace_id) then
    raise exception 'unknown order with a business on another server' using errcode = 'DKU04';
  end if;
  perform 1 from public.remote_business_links l where l.link_id = r.link_id for update;
  select * into r from public.remote_orders o where o.id = r.id for update;
  return r;
end;
$function$
