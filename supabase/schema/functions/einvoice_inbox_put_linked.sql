-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_inbox_put_linked(p_invoice invoices, p_buyer uuid, p_link_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_credited public.invoices;
  v_supplier public.suppliers;
  v_entry public.einvoice_inbox;
  v_open public.einvoice_inbox;
  v_same_account boolean;
  v_other_account boolean := false;
  v_net bigint;
  v_gross bigint;
  v_doc jsonb;
  v_lines jsonb := public.linked_invoice_lines(p_invoice);
  v_pay_to jsonb := coalesce(p_invoice.legal_snapshot -> 'payment', '{}'::jsonb);
  v_stated text[] := public.einvoice_company_keys(array[p_invoice.parties #>> '{seller,vat_id}'], '{}');
  v_recorded text[];
  v_other_tax_number boolean;
  v_order text := nullif(left(btrim(coalesce(nullif(p_invoice.parties #>> '{buyer,order}', ''), p_invoice.parties #>> '{buyer,reference}')), 120), '');
begin
  perform pg_advisory_xact_lock(hashtextextended('einvoice-inbox:' || p_buyer::text, 0));
  if exists (select 1 from public.einvoice_inbox i where i.workspace_id = p_buyer and i.source_invoice_id = p_invoice.id) then
    return;
  end if;
  select s.* into v_supplier from public.party_links l join public.suppliers s on s.id = l.supplier_id where l.id = p_link_id;
  v_recorded := public.einvoice_company_keys(array[v_supplier.tax_id_entered, v_supplier.tax_identifier], '{}');
  v_other_tax_number := v_stated <> '{}' and v_recorded <> '{}' and not v_stated && v_recorded;
  select o.* into v_credited from public.invoices o where o.id = p_invoice.credit_of_invoice_id;
  select sum((t ->> 'net_cents')::bigint), sum((t ->> 'gross_cents')::bigint) into v_net, v_gross
    from jsonb_array_elements(case when jsonb_typeof(p_invoice.vat_totals) = 'array' then p_invoice.vat_totals else '[]' end) t;
  v_gross := abs(coalesce(v_gross, p_invoice.total_cents));
  v_net := abs(coalesce(v_net, p_invoice.total_cents));
  v_doc := jsonb_build_object(
    'number', p_invoice.number, 'document_type', case when p_invoice.credit_of_invoice_id is null then '380' else '381' end,
    'issue_date', (select (p_invoice.issued_at at time zone w.timezone)::date from public.workspaces w where w.id = p_invoice.workspace_id),
    'currency', p_invoice.currency, 'net_cents', v_net, 'tax_cents', v_gross - v_net, 'gross_cents', v_gross,
    'supplier_vat_id', coalesce(p_invoice.parties #>> '{seller,vat_id}', ''));
  for v_entry in
  select e.* from public.einvoice_inbox_same_number(p_buyer, v_doc, v_supplier.id) e
   where e.source_invoice_id is null and public.einvoice_inbox_same_content(e, v_doc)
     and not public.einvoice_inbox_differs(e, p_invoice.due_on, null, v_lines, v_pay_to, false) && '{due_date,lines}'
     and (e.supplier_id = v_supplier.id
          or e.supplier_id is null and public.supplier_record_has_tax_number(p_buyer, v_supplier.id, e.supplier_vat_id))
   order by e.id
  loop
    -- a decision taken at this moment is waited for
    select i.* into v_entry from public.einvoice_inbox i where i.id = v_entry.id for update;
    v_same_account := public.einvoice_file_agrees_on_account(v_entry.source_xml, v_pay_to);
    if v_entry.status = 'matched' and v_same_account and v_stated && v_recorded then return; end if;
    if v_entry.status = 'received' then
      v_open := coalesce(v_open, v_entry);
    else
      v_other_account := v_other_account or not v_same_account;
    end if;
  end loop;
  if v_open.id is not null then
    v_same_account := public.einvoice_file_agrees_on_account(v_open.source_xml, v_pay_to);
    update public.einvoice_inbox
       set source_invoice_id = p_invoice.id, link_id = p_link_id, lines = v_lines,
           pay_to = case when v_same_account then v_pay_to end,
           credited_number = v_credited.number, credited_invoice_id = v_credited.id, order_reference = v_order,
           check_reasons = check_reasons || array_remove(array[case when v_other_tax_number then 'tax_number' end,
                                                               case when not v_same_account then 'pay_to' end], null)
     where id = v_open.id;
    return;
  end if;
  insert into public.einvoice_inbox
    (workspace_id, origin, source_invoice_id, link_id, lines, pay_to, credited_number, credited_invoice_id, order_reference, document_type,
     invoice_number, issue_date, due_date, currency, supplier_name, supplier_vat_id, supplier_id, net_cents, tax_cents,
     gross_cents, same_number_as, check_reasons)
  values
    (p_buyer, 'linked', p_invoice.id, p_link_id, v_lines, v_pay_to, v_credited.number, v_credited.id, v_order, v_doc ->> 'document_type',
     p_invoice.number, (v_doc ->> 'issue_date')::date, p_invoice.due_on, p_invoice.currency,
     left(coalesce(nullif(p_invoice.parties #>> '{seller,name}', ''), p_invoice.workspace_name), 300),
     left(v_doc ->> 'supplier_vat_id', 40), v_supplier.id, v_net, v_gross - v_net, v_gross,
     public.einvoice_same_number_as(p_buyer, v_doc, v_supplier.id, p_invoice.due_on, null, v_lines, v_pay_to),
     array_remove(array[
       case when exists (select 1 from public.einvoice_inbox_same_number(p_buyer, v_doc, v_supplier.id)) then 'same_number' end,
       case when v_other_tax_number then 'tax_number' end,
       case when v_other_account then 'pay_to' end], null));
end;
$function$
