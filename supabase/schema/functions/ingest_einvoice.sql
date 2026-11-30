-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.ingest_einvoice(p_workspace_id uuid, p_syntax text, p_xml text, p_parsed jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member uuid;
  v_hash text;
  v_id uuid;
begin
  if not public.has_permission(p_workspace_id, 'approveExpenses') then
    raise exception 'not allowed to receive supplier invoices';
  end if;
  if not public.feature_effective(p_workspace_id, 'einvoiceCustomerDelivery') then
    raise exception 'e-invoicing is switched off in this space';
  end if;
  if p_parsed is null or jsonb_typeof(p_parsed) <> 'object' then
    raise exception 'the parsed invoice is missing';
  end if;
  select id into v_member from public.members
   where workspace_id = p_workspace_id and user_id = auth.uid() and status = 'active';
  v_hash := encode(sha256(convert_to(p_xml, 'UTF8')), 'hex');
  if exists (select 1 from public.einvoice_inbox
              where workspace_id = p_workspace_id and document_hash = v_hash) then
    raise exception 'this invoice is already in the inbox';
  end if;
  if (p_parsed ->> 'gross_cents')::bigint is distinct from
     (p_parsed ->> 'net_cents')::bigint + (p_parsed ->> 'tax_cents')::bigint then
    raise exception 'net plus tax is not the gross amount';
  end if;
  insert into public.einvoice_inbox
    (workspace_id, syntax, document_hash, source_xml, document_type,
     invoice_number, issue_date, due_date, currency, supplier_name,
     supplier_vat_id, supplier_endpoint, net_cents, tax_cents, gross_cents)
  values
    (p_workspace_id, p_syntax, v_hash, p_xml,
     coalesce(nullif(p_parsed ->> 'document_type', ''), '380'),
     p_parsed ->> 'number', (p_parsed ->> 'issue_date')::date,
     nullif(p_parsed ->> 'due_date', '')::date, p_parsed ->> 'currency',
     p_parsed ->> 'supplier_name',
     coalesce(p_parsed ->> 'supplier_vat_id', ''),
     coalesce(p_parsed ->> 'supplier_endpoint', ''),
     (p_parsed ->> 'net_cents')::bigint, (p_parsed ->> 'tax_cents')::bigint,
     (p_parsed ->> 'gross_cents')::bigint)
  returning id into v_id;
  perform public.supplier_link_source('einvoice_inbox', v_id);
  return v_id;
end;
$function$
