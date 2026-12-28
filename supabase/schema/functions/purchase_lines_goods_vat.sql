-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_lines_goods_vat()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.stock_order_vat_follow(d.purchase_order_id, public.purchase_day(d, coalesce(nullif(w.timezone, ''), 'UTC')))
    from public.purchase_documents d join public.workspaces w on w.id = d.workspace_id
   where d.id = new.purchase_id and d.kind = 'bill' and d.state = 'approved' and d.purchase_order_id is not null;
  return null;
end;
$function$
