-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_send_basis(p_invoice_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_snapshot jsonb;
  v_country text;
begin
  select i.workspace_id, i.legal_snapshot into v_ws, v_snapshot
    from public.invoices i where i.id = p_invoice_id;
  -- The right to issue first: a caller without it and an unknown invoice get
  -- the same answer.
  if v_ws is null or auth.uid() is null
     or not public.has_permission(v_ws, 'issueInvoices') then
    raise exception 'no such invoice to send' using errcode = 'DKN01';
  end if;
  v_country := coalesce(v_snapshot ->> 'seller_country', '');
  return jsonb_build_object(
    'payment', v_snapshot -> 'payment',
    'payment_today', v_snapshot -> 'payment' is null,
    'reference_today', v_snapshot ->> 'tax_reference_revision' is null
      or v_snapshot ->> 'tax_reference_revision' <> public.tax_reference_revision(v_country));
end;
$function$
