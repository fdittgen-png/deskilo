-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_inbox_entry_v1(p_inbox_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v public.einvoice_inbox;
begin
  select i.* into v from public.einvoice_inbox i where i.id = p_inbox_id;
  if v.id is null or public.mcp_is_delegated() or not public.has_permission(v.workspace_id, 'viewFinances') then
    raise exception 'unknown document' using errcode = 'DKN01';
  end if;
  -- a business at rest reads and writes nothing
  if v.opened_at is null and not exists (select 1 from public.businesses_at_rest r where r.workspace_id = v.workspace_id) then
    update public.einvoice_inbox i set opened_at = now() where i.id = v.id and i.opened_at is null;
  end if;
  return jsonb_build_object(
    'id', v.id, 'origin', v.origin, 'has_file', v.source_xml is not null, 'status', v.status, 'reject_reason', v.reject_reason,
    'document_type', v.document_type, 'invoice_number', v.invoice_number, 'issue_date', v.issue_date, 'due_date', v.due_date,
    'currency', v.currency, 'supplier_name', v.supplier_name, 'supplier_vat_id', v.supplier_vat_id,
    'net_cents', v.net_cents, 'tax_cents', v.tax_cents, 'gross_cents', v.gross_cents,
    'lines', v.lines, 'check_reasons', to_jsonb(v.check_reasons),
    'same_number_as', v.same_number_as, 'supplier_reads_refusal', v.status = 'received' and public.einvoice_entry_told_since(v) is not null,
    'supplier', (select jsonb_build_object('id', s.id, 'number', s.supplier_number, 'name', s.name, 'status', s.status)
                   from public.suppliers s where s.id = v.supplier_id),
    'account', public.einvoice_account_to_pay(v),
    'accounts', (select jsonb_agg(jsonb_build_object('account', split_part(a, ' ', 1), 'bank_code', nullif(split_part(a, ' ', 2), '')) order by n)
                   from unnest(public.einvoice_entry_accounts(v)) with ordinality z(a, n)),
    'order_reference', v.order_reference, 'order', public.einvoice_entry_order(v),
    'credited_number', v.credited_number,
    'credited_purchase', (select jsonb_build_object('id', d.id, 'reference', d.original_reference, 'state', d.state)
                            from public.purchase_documents d where d.id = public.einvoice_entry_credited_bill(v)),
    'purchase', (select jsonb_build_object('id', d.id, 'state', d.state)
                   from public.purchase_sources s join public.purchase_documents d on d.id = s.purchase_id
                  where s.workspace_id = v.workspace_id and s.source_kind = 'inbox' and s.source_id = v.id));
end;
$function$
