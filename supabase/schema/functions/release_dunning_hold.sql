-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.release_dunning_hold(p_invoice_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
begin
  select workspace_id into v_ws from public.invoices where id = p_invoice_id;
  if v_ws is null or auth.uid() is null or not public.has_permission(v_ws, 'issueInvoices') then
    raise exception 'only whoever issues the invoices of this space releases a hold';
  end if;
  update public.invoice_dunning_holds
     set released_at = public.business_now(v_ws), released_by = auth.uid()
   where invoice_id = p_invoice_id and released_at is null;
  if not found then
    raise exception 'this invoice is not on hold';
  end if;
end $function$
