-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_products_keep(p_receipt_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  update public.counter_receipt_lines x
     set frozen = jsonb_set(x.frozen, '{input}', coalesce(x.frozen -> 'input', '{}'::jsonb) || jsonb_build_object('session_product',
           (select p.id from public.session_entitlement_products p where p.workspace_id = x.workspace_id and p.catalogue_item_id = x.item_id and p.active)))
   where x.receipt_id = p_receipt_id and x.item_id is not null;
end;
$function$
