-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_sale_on_credit()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if tg_table_name = 'session_entitlements' then
    perform public.session_sale_take_back(new.workspace_id, new.id, null);
  else
    perform public.session_sale_credited(new.workspace_id, coalesce(new.credit_of_invoice_id, new.id),
                                         tg_op = 'UPDATE' and new.credit_of_invoice_id is not null);
  end if;
  return null;
exception when raise_exception or integrity_constraint_violation or data_exception then
  -- what is left of the sale stays below nothing, and the figure says it is partial
  raise warning 'a credit was not taken from the classes it paid: %', sqlerrm;
  return null;
end
$function$
