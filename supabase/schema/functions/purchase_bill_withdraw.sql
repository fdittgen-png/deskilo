-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_bill_withdraw(p_bill_id uuid, p_invoice_id uuid, p_member_id uuid, p_request_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  b public.purchase_documents;
  o public.purchase_obligations;
  v_id uuid;
  v_today date;
begin
  select * into b from public.purchase_documents x where x.id = p_bill_id;
  select * into o from public.purchase_obligations x where x.purchase_id = b.id and x.creditor_kind = 'supplier';
  v_today := public.workspace_today(b.workspace_id);
  insert into public.purchase_documents
    (workspace_id, kind, supplier_id, original_reference, original_date, received_on, service_from, service_to, currency, category,
     category_id, submitter_member_id, submitted_by_member_id, payer_kind, original_document_id, gives_way_to)
  values (b.workspace_id, 'credit_note', b.supplier_id,
          -- the number of the invoice: it is what the books and the lists name the withdrawal by
          (select i.original_reference from public.purchase_documents i where i.id = p_invoice_id),
          v_today, v_today, b.service_from, b.service_to, b.currency, b.category, b.category_id, p_member_id, p_member_id, 'unpaid', b.id, p_invoice_id)
  returning id into v_id;
  -- every column of a line, those a later migration adds as well: the withdrawal mirrors its bill
  insert into public.purchase_lines
  select (jsonb_populate_record(null::public.purchase_lines,
                                to_jsonb(l) || jsonb_build_object('id', gen_random_uuid(), 'purchase_id', v_id))).*
    from public.purchase_lines l where l.purchase_id = b.id;
  insert into public.document_exchange_rates
    (workspace_id, document_kind, document_id, currency, functional_currency, rate, rate_date, source, recorded_by_member_id)
  select x.workspace_id, x.document_kind, v_id, x.currency, x.functional_currency, x.rate, x.rate_date, x.source, x.recorded_by_member_id
    from public.document_exchange_rates x
   where x.workspace_id = b.workspace_id and x.document_kind = 'purchase' and x.document_id = b.id;
  update public.purchase_documents x
     set state = 'approved', decided_by_member_id = p_member_id, decided_at = public.business_now(b.workspace_id),
         supplier_snapshot = b.supplier_snapshot, recipient_snapshot = b.recipient_snapshot
   where x.id = v_id;
  insert into public.purchase_settlement_allocations (workspace_id, obligation_id, kind, amount_cents, credit_document_id, request_id, actor_member_id)
  values (o.workspace_id, o.id, 'credit', o.amount_cents, v_id, p_request_id, p_member_id);
  update public.purchase_obligations x set revision = x.revision + 1 where x.id = o.id;
  return v_id;
end;
$function$
