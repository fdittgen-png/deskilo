-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.match_invoice(p_invoice_id uuid, p_payment_ledger_id uuid, p_resolution text, p_note text DEFAULT ''::text, p_amount_cents integer DEFAULT NULL::integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_workspace uuid;
  v_actor public.members;
begin
  select workspace_id into v_workspace from public.invoices where id = p_invoice_id;
  if v_workspace is null then raise exception 'unknown invoice' using errcode = 'P0001'; end if;
  -- #816 — the matrix alone decides who matches.
  v_actor := public.issuing_member(v_workspace);
  -- #513 — the CENTRAL permission decides: owner always passes,
  -- co-owner/admin/member per the workspace's role matrix; the
  -- legacy adminInvoicing flag keeps granting inside
  -- has_permission for compatibility.
  if not public.has_permission(v_workspace, 'issueInvoices') then
    raise exception 'admins may not issue invoices here' using errcode = 'P0001';
  end if;
  perform public.match_invoice_part(v_actor, p_invoice_id, p_payment_ledger_id,
    p_resolution, p_note, p_amount_cents);
end;
$function$
