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
  v_supplier uuid;
  v_id uuid;
  v_net bigint;
  v_gross bigint;
  v_doc jsonb;
  v_lines jsonb := public.linked_invoice_lines(p_invoice);
  v_pay_to jsonb := coalesce(p_invoice.legal_snapshot -> 'payment', '{}'::jsonb);
begin
  perform pg_advisory_xact_lock(hashtextextended('einvoice-inbox:' || p_buyer::text, 0));
  if exists (select 1 from public.einvoice_inbox i where i.workspace_id = p_buyer and i.source_invoice_id = p_invoice.id) then
    return;
  end if;
  select l.supplier_id into v_supplier from public.party_links l where l.id = p_link_id;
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
  select e.id into v_id from public.einvoice_inbox_same_number(p_buyer, v_doc, v_supplier) e
   where e.source_invoice_id is null and public.einvoice_inbox_same_content(e, v_doc) order by e.id limit 1;
  if v_id is not null then
    update public.einvoice_inbox
       set source_invoice_id = p_invoice.id, link_id = p_link_id, lines = v_lines, pay_to = v_pay_to,
           credited_number = v_credited.number, credited_invoice_id = v_credited.id
     where id = v_id;
    return;
  end if;
  insert into public.einvoice_inbox
    (workspace_id, origin, source_invoice_id, link_id, lines, pay_to, credited_number, credited_invoice_id, document_type,
     invoice_number, issue_date, due_date, currency, supplier_name, supplier_vat_id, supplier_id, net_cents, tax_cents,
     gross_cents, check_reason)
  values
    (p_buyer, 'linked', p_invoice.id, p_link_id, v_lines, v_pay_to, v_credited.number, v_credited.id, v_doc ->> 'document_type',
     p_invoice.number, (v_doc ->> 'issue_date')::date, p_invoice.due_on, p_invoice.currency,
     left(coalesce(nullif(p_invoice.parties #>> '{seller,name}', ''), p_invoice.workspace_name), 300),
     left(v_doc ->> 'supplier_vat_id', 40), v_supplier, v_net, v_gross - v_net, v_gross,
     case when exists (select 1 from public.einvoice_inbox_same_number(p_buyer, v_doc, v_supplier)) then 'same_number' end);
end;
$function$
