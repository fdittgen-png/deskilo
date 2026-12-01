-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_unit_uses(p_workspace_id uuid, p_code text)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select (select count(*) from public.services where workspace_id = p_workspace_id and inventory_unit = p_code)
       + (select count(*) from public.item_groups where workspace_id = p_workspace_id and (inventory_unit = p_code or default_purchase_unit = p_code))
       + (select count(*) from public.item_units where workspace_id = p_workspace_id and unit = p_code)
       + (select count(*) from public.item_codes where workspace_id = p_workspace_id and unit = p_code)
       + (select count(*) from public.purchase_lines where workspace_id = p_workspace_id and unit = p_code)
       + (select count(*) from public.purchase_order_lines where workspace_id = p_workspace_id and unit = p_code)
       + (select count(*) from public.stock_movements where workspace_id = p_workspace_id and entered_unit = p_code)
       + (select count(*) from public.stock_receipt_allocations where workspace_id = p_workspace_id and entered_unit = p_code)
       + (select count(*) from public.stock_tags where workspace_id = p_workspace_id and unit_code = p_code)
       + (select count(*) from public.supplier_item_mappings where workspace_id = p_workspace_id and purchase_unit = p_code)
       + (select count(*) from public.invoices where workspace_id = p_workspace_id
           and jsonb_path_exists(lines, '$[*] ? (@.unit.code == $c || @.commercial.unit.code == $c)', jsonb_build_object('c', p_code)))
       + (select count(*) from public.customer_quote_revisions where workspace_id = p_workspace_id
           and jsonb_path_exists(lines, '$[*] ? (@.unit.code == $c || @.commercial.unit.code == $c)', jsonb_build_object('c', p_code)))
       + (select count(*) from public.standalone_invoice_drafts where workspace_id = p_workspace_id
           and jsonb_path_exists(lines, '$[*] ? (@.unit.code == $c || @.commercial.unit.code == $c)', jsonb_build_object('c', p_code)));
$function$
