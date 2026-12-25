-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_sale_on_credit()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_invoice uuid;
  v_id uuid;
begin
  if tg_table_name = 'session_entitlements' then
    perform public.session_sale_take_back(new.workspace_id, new.id, null);
    return null;
  end if;
  v_invoice := coalesce(new.credit_of_invoice_id, new.id);
  for v_id in select e.id from public.session_entitlements e
               where e.workspace_id = new.workspace_id and e.source_invoice_id = v_invoice order by e.id for update loop
    perform public.session_sale_take_back(new.workspace_id, v_id, null);
  end loop;
  perform pg_advisory_xact_lock(hashtextextended('session_sale:' || v_invoice::text, 0));
  if exists (select 1 from public.session_sale_allocations a
              where a.workspace_id = new.workspace_id and a.invoice_id = v_invoice and a.entitlement_id is null) then
    perform public.session_sale_take_back(new.workspace_id, null, v_invoice);
  end if;
  return null;
exception when raise_exception or integrity_constraint_violation or data_exception then
  -- what is left of the sale stays below nothing, and the figure says it is partial
  raise warning 'a credit was not taken from the classes it paid: %', sqlerrm;
  return null;
end
$function$
