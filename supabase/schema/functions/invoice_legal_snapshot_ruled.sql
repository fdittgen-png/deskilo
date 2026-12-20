-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_legal_snapshot_ruled(p_invoice invoices)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rules jsonb := public.invoice_tax_rules(p_invoice);
  v_body jsonb;
begin
  if v_rules is null or p_invoice.legal_snapshot is null then
    return p_invoice.legal_snapshot;
  end if;
  v_body := (p_invoice.legal_snapshot - 'fingerprint') || jsonb_build_object('tax_rules', v_rules);
  return v_body || jsonb_build_object('fingerprint',
    encode(extensions.digest(convert_to(v_body::text, 'UTF8'), 'sha256'), 'hex'));
end;
$function$
