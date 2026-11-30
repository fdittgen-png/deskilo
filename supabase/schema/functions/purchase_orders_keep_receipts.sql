-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_orders_keep_receipts()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if exists (select 1 from public.purchase_order_receipts r where r.order_id = old.id)
     and exists (select 1 from public.workspaces w where w.id = old.workspace_id) then
    raise exception 'an order that received goods is kept: cancel it instead'
      using errcode = 'DKG08';
  end if;
  return old;
end;
$function$
