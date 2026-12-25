-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_inbox_take(p_workspace_id uuid, p_syntax text, p_xml text, p_parsed jsonb, p_compare boolean, OUT inbox_id uuid, OUT outcome text)
 RETURNS record
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_hash text := encode(sha256(convert_to(p_xml, 'UTF8')), 'hex');
begin
  if not public.feature_effective(p_workspace_id, 'einvoiceCustomerDelivery') then
    raise exception 'e-invoicing is switched off in this space' using errcode = 'DKI14', detail = 'feature_off';
  end if;
  if p_parsed is null or jsonb_typeof(p_parsed) <> 'object' then
    raise exception 'the parsed invoice is missing' using errcode = 'DKI16', detail = 'nothing_read';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('einvoice-inbox:' || p_workspace_id::text, 0));
  select i.id into inbox_id from public.einvoice_inbox i where i.workspace_id = p_workspace_id and i.document_hash = v_hash;
  if inbox_id is not null then
    outcome := 'known';
    return;
  end if;
  if (p_parsed ->> 'gross_cents')::bigint is distinct from
     (p_parsed ->> 'net_cents')::bigint + (p_parsed ->> 'tax_cents')::bigint then
    outcome := 'totals_differ';
    return;
  end if;
  if p_compare then
    outcome := public.einvoice_aside_reason(p_workspace_id, p_parsed);
    if outcome is not null then return; end if;
  end if;
  insert into public.einvoice_inbox
    (workspace_id, syntax, document_hash, source_xml, document_type, invoice_number, issue_date, due_date, currency,
     supplier_name, supplier_vat_id, supplier_endpoint, net_cents, tax_cents, gross_cents)
  values
    (p_workspace_id, p_syntax, v_hash, p_xml, coalesce(nullif(p_parsed ->> 'document_type', ''), '380'),
     p_parsed ->> 'number', (p_parsed ->> 'issue_date')::date, nullif(p_parsed ->> 'due_date', '')::date,
     p_parsed ->> 'currency', p_parsed ->> 'supplier_name', coalesce(p_parsed ->> 'supplier_vat_id', ''),
     coalesce(p_parsed ->> 'supplier_endpoint', ''), (p_parsed ->> 'net_cents')::bigint,
     (p_parsed ->> 'tax_cents')::bigint, (p_parsed ->> 'gross_cents')::bigint)
  returning id into inbox_id;
  perform public.supplier_link_source('einvoice_inbox', inbox_id);
  outcome := 'stored';
end;
$function$
