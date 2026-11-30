-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.store_invoice_original(p_invoice_id uuid, p_pdf_sha256 text, p_xml text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_inv public.invoices;
  v_path text;
  v_bytes bigint;
  v_doc xml;
  v_ns text[] := array[
    array['rsm', 'urn:un:unece:uncefact:data:standard:CrossIndustryInvoice:100'],
    array['ram', 'urn:un:unece:uncefact:data:standard:ReusableAggregateBusinessInformationEntity:100']];
  v_found xml[];
  v_number text;
  v_currency text;
  v_due text;
  v_due_minor numeric;
  v_xml_sha text;
begin
  -- an invoice the caller may not issue in, and one that does not exist,
  -- answer alike
  select * into v_inv from public.invoices where id = p_invoice_id;
  if v_inv.id is null or public.mcp_is_delegated()
     or not coalesce(public.has_permission(v_inv.workspace_id, 'issueInvoices'), false) then
    raise exception 'not allowed to issue invoices' using errcode = '42501';
  end if;
  if not v_inv.keeps_original then
    raise exception 'this invoice was issued before its original was kept' using errcode = '22023';
  end if;
  if exists (select 1 from public.invoice_originals o where o.invoice_id = p_invoice_id) then
    raise exception 'this invoice already has its original' using errcode = '23505';
  end if;

  -- the PDF: at the path its declared digest names, already stored
  if coalesce(p_pdf_sha256, '') !~ '^[0-9a-f]{64}$' then
    raise exception 'the PDF''s digest is not a SHA-256' using errcode = '22023';
  end if;
  v_path := v_inv.workspace_id || '/' || v_inv.id || '/' || p_pdf_sha256 || '.pdf';
  select (o.metadata ->> 'size')::bigint into v_bytes
    from storage.objects o where o.bucket_id = 'invoice-originals' and o.name = v_path;
  if v_bytes is null then
    raise exception 'the original''s PDF is not stored' using errcode = '22023';
  end if;

  -- the XML: its size first, before it is parsed; then each value from its
  -- one place in the document -- none, or two, is no value
  if octet_length(coalesce(p_xml, '')) > public.invoice_original_xml_max_bytes() then
    raise exception 'the structured part is larger than % bytes', public.invoice_original_xml_max_bytes()
      using errcode = '22023';
  end if;
  begin
    v_doc := xmlparse(document coalesce(p_xml, ''));
  exception when others then
    raise exception 'the structured part is not an XML document' using errcode = '22023';
  end;
  v_found := xpath('/rsm:CrossIndustryInvoice/rsm:ExchangedDocument/ram:ID/text()', v_doc, v_ns);
  v_number := case when cardinality(v_found) = 1 then v_found[1]::text end;
  v_found := xpath('/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction'
                   '/ram:ApplicableHeaderTradeSettlement/ram:InvoiceCurrencyCode/text()', v_doc, v_ns);
  v_currency := case when cardinality(v_found) = 1 then v_found[1]::text end;
  v_found := xpath('/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction'
                   '/ram:ApplicableHeaderTradeSettlement/ram:SpecifiedTradeSettlementHeaderMonetarySummation'
                   '/ram:DuePayableAmount/text()', v_doc, v_ns);
  v_due := case when cardinality(v_found) = 1 then v_found[1]::text end;
  if v_number is distinct from v_inv.number then
    raise exception 'the structured part does not name this invoice''s number' using errcode = '22023';
  end if;
  if v_currency is distinct from v_inv.currency then
    raise exception 'the structured part does not name this invoice''s currency' using errcode = '22023';
  end if;
  begin
    v_due_minor := v_due::numeric * power(10::numeric, public.currency_minor_digits(v_inv.currency));
  exception when others then
    v_due_minor := null;
  end;
  if v_due_minor is distinct from v_inv.total_cents::numeric then
    raise exception 'the structured part does not name this invoice''s amount due' using errcode = '22023';
  end if;

  v_xml_sha := encode(sha256(convert_to(p_xml, 'UTF8')), 'hex');
  insert into public.invoice_originals (invoice_id, workspace_id, path, pdf_bytes, pdf_sha256, xml, xml_sha256)
  values (v_inv.id, v_inv.workspace_id, v_path, v_bytes, p_pdf_sha256, p_xml, v_xml_sha);
  perform public.record_provenance(v_inv.workspace_id, 'invoice_original', v_inv.id,
    jsonb_build_object('stored_by', auth.uid(), 'number', v_inv.number),
    '{}'::jsonb,
    jsonb_build_object('path', v_path, 'pdf_sha256', p_pdf_sha256, 'pdf_bytes', v_bytes,
                       'xml_sha256', v_xml_sha, 'xml_bytes', octet_length(p_xml)));
  return jsonb_build_object('invoice_id', v_inv.id, 'path', v_path, 'pdf_bytes', v_bytes,
                            'pdf_sha256', p_pdf_sha256, 'xml_sha256', v_xml_sha);
end;
$function$
