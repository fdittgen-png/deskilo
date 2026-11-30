-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.place_dunning_hold(p_invoice_id uuid, p_reason text, p_note text DEFAULT ''::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_id uuid;
begin
  select workspace_id into v_ws from public.invoices where id = p_invoice_id;
  if v_ws is null or auth.uid() is null or not public.has_permission(v_ws, 'issueInvoices') then
    raise exception 'only whoever issues the invoices of this space places a hold';
  end if;
  perform 1 from public.invoices where id = p_invoice_id for update;
  if exists (select 1 from public.invoice_dunning_holds
              where invoice_id = p_invoice_id and released_at is null) then
    raise exception 'this invoice is already on hold';
  end if;
  insert into public.invoice_dunning_holds (workspace_id, invoice_id, reason, note, placed_by)
  values (v_ws, p_invoice_id, p_reason, coalesce(btrim(p_note), ''), auth.uid())
  returning id into v_id;
  return v_id;
end $function$
