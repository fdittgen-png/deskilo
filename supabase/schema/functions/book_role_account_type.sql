-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.book_role_account_type(p_role text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
begin
  if p_role !~ '^[a-z_]+(:[A-Za-z0-9_.-]{1,40})?$' then return null; end if;
  return case split_part(p_role, ':', 1)
      when 'customers' then 'asset'
      when 'bank' then 'asset'
      when 'cash' then 'asset'
      when 'card_receipts' then 'asset'
      when 'cash_difference' then 'expense'
      when 'vat_input' then 'asset'
      when 'clearing' then 'asset'
      when 'fixed_assets' then 'asset'
      when 'stock' then 'asset'
      when 'prepayments' then 'asset'
      when 'deposits' then 'asset'
      when 'own_money' then 'equity'
      when 'suppliers' then 'liability'
      when 'vat_output' then 'liability'
      when 'vat_pending' then 'liability'
      when 'revenue' then 'income'
      when 'revenue_goods' then 'income'
      when 'other_income' then 'income'
      when 'expenses' then 'expense'
      when 'purchases_goods' then 'expense'
      when 'write_off' then 'expense'
      when 'cash_discount' then 'expense'
      when 'fees' then 'expense'
    end;
end;
$function$
