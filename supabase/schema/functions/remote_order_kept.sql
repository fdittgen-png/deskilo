-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_order_kept()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if tg_table_name = 'customer_orders' then
    -- the row of the business is gone already when all of it is deleted
    if exists (select 1 from public.workspaces w where w.id = old.workspace_id) then
      perform public.remote_order_hold(old.workspace_id, old.id, null);
    end if;
    return old;
  elsif tg_table_name = 'customer_order_revisions' then
    if exists (select 1 from public.remote_orders o join public.remote_business_links l on l.link_id = o.link_id
                where o.sales_order_id = new.order_id and o.state = 'confirmed' and l.ended_at is null) then
      perform public.refuse('DKR22', '{"state": "confirmed"}', 'an order confirmed to a business on another server is not changed');
    end if;
    return new;
  end if;
  if new.purchase_order_id is not null then
    perform public.remote_order_no_other_way(new.purchase_order_id);
  end if;
  if exists (select 1 from public.remote_orders o where o.sales_order_id = new.sales_order_id and o.state in ('open', 'confirmed')) then
    perform public.refuse('DKR19', null, 'this order is under way with a business on another server');
  end if;
  return new;
end;
$function$
