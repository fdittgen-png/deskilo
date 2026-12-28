-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_documents_goods_vat()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.stock_order_vat_follow(coalesce(new.purchase_order_id, b.purchase_order_id),
            public.purchase_day(new, coalesce(nullif(w.timezone, ''), 'UTC')))
    from public.workspaces w left join public.purchase_documents b on b.id = new.original_document_id and b.workspace_id = w.id
   where w.id = new.workspace_id and coalesce(new.purchase_order_id, b.purchase_order_id) is not null;
  return null;
end;
$function$
