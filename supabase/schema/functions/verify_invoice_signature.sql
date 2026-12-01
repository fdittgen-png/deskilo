-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.verify_invoice_signature(p_invoice_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v public.invoices; v_sig text;
begin
  select * into v from public.invoices where id = p_invoice_id;
  if v.id is null or not public.may_view_invoice(p_invoice_id) then
    raise exception 'unknown invoice';
  end if;
  v_sig := encode(extensions.digest(convert_to(concat_ws('|',
      v.id::text, v.number, v.workspace_id::text, v.member_id::text,
      v.member_name, v.member_address, v.workspace_name,
      coalesce(v.workspace_address, ''), v.issuer_name,
      v.period, v.lines::text, v.total_cents::text, v.currency,
      v.issued_at::date::text, coalesce(v.replaces_invoice_id::text, ''),
      coalesce(v.replaces_number, ''), coalesce(v.details::text, ''),
      v.parties::text, v.vat_totals::text, v.kind),
      'UTF8'), 'sha256'), 'hex');
  if v_sig = v.signature then return 'verified'; end if;
  if v.signature_algo is null then return 'unverifiable'; end if;
  return 'altered';
end;
$function$
