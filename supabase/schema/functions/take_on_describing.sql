-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_describing(p_kind text)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case p_kind
    when 'customers' then array[
      'billing_parties',         -- the name, address and numbers of the customer
      'customer_addresses',      -- further addresses of the customer
      'customer_contacts']       -- the people to ask there
    when 'suppliers' then array[
      'supplier_contacts',       -- the people to ask there
      'supplier_bank_revisions', -- the account the supplier is paid to
      'supplier_item_mappings']  -- under which number and terms the supplier sells an item
    when 'items' then array[
      'item_units',              -- the units the item is counted in
      'item_codes',              -- its barcodes
      'item_variants',           -- its sizes and colours
      'stock_balances',          -- the sum of its movements, which are asked themselves
      'stock_lots',              -- what a movement brought in, with its cost
      'stock_reorder_points',    -- when to order it again
      'supplier_item_mappings']  -- from whom and on which terms it is bought
    when 'stock' then array[
      'stock_balances']          -- the sum of the movements of the lot
  end;
$function$
