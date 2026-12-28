-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_legal_snapshot_credited(p_invoice invoices)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_credited jsonb;
  v_notes_on date;
  v_body jsonb;
begin
  if p_invoice.credit_of_invoice_id is null then return p_invoice.legal_snapshot; end if;
  select i.legal_snapshot, public.business_day(i.workspace_id, i.issued_at)
    into v_credited, v_notes_on
    from public.invoices i where i.id = p_invoice.credit_of_invoice_id and i.workspace_id = p_invoice.workspace_id;
  v_body := p_invoice.legal_snapshot - 'fingerprint' - 'vat_exigibility_goods' - 'flat_rate_regime';
  if v_credited is not null then v_body := v_body - 'vat_exigibility'; end if;
  v_body := v_body || jsonb_strip_nulls(jsonb_build_object(
    'vat_exigibility', v_credited ->> 'vat_exigibility',
    'vat_exigibility_goods', v_credited ->> 'vat_exigibility_goods',
    'flat_rate_regime', v_credited ->> 'flat_rate_regime',
    'notes_on', v_notes_on));
  return v_body || jsonb_build_object('fingerprint',
    encode(extensions.digest(convert_to(v_body::text, 'UTF8'), 'sha256'), 'hex'));
end
$function$
