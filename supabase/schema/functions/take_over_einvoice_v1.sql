-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_over_einvoice_v1(p_workspace_id uuid, p_inbox_id uuid, p_payload jsonb, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_entry public.einvoice_inbox;
  v_there public.purchase_documents;
  v_draft jsonb;
begin
  perform public.command_actor(p_workspace_id, 'managePurchases', 'purchases', 'taking over an invoice is not available',
                               'purchases are switched off in this space', '0A000');
  if p_request_id is null then
    raise exception 'taking over needs a request of its own' using errcode = 'DK409';
  end if;
  select i.* into v_entry from public.einvoice_inbox i where i.id = p_inbox_id and i.workspace_id = p_workspace_id for update;
  if v_entry.id is null then
    raise exception 'unknown document' using errcode = 'DKN01';
  end if;
  select d.* into v_there from public.purchase_sources s join public.purchase_documents d on d.id = s.purchase_id
   where s.workspace_id = p_workspace_id and s.source_kind = 'inbox' and s.source_id = v_entry.id;
  if v_entry.status = 'rejected' or v_there.state in ('rejected', 'cancelled') or v_entry.status = 'matched' and v_there.id is null then
    perform public.refuse('DKD01', jsonb_build_object('state', coalesce(v_there.state, v_entry.status), 'purchase_id', v_there.id),
                          'this invoice was already decided');
  end if;
  if v_there.id is not null then
    return jsonb_build_object('purchase_id', v_there.id, 'revision', v_there.revision, 'state', v_there.state, 'created', false);
  end if;
  if nullif(p_payload ->> 'supplier_id', '')::uuid <> v_entry.supplier_id then
    perform public.refuse('DKG11', '{"field": "supplier_id", "reason": "not_of_the_invoice"}'::jsonb, 'the invoice belongs to another supplier');
  end if;
  v_draft := public.save_purchase_draft_v1(p_workspace_id, p_request_id, 0, (p_payload - 'purchase_id') || jsonb_strip_nulls(jsonb_build_object(
    'kind', case when v_entry.document_type in ('381', '396', '261') then 'credit_note' else 'bill' end, 'supplier_id', v_entry.supplier_id)));
  perform public.link_purchase_source_v1(p_workspace_id, (v_draft ->> 'purchase_id')::uuid, 'inbox', v_entry.id,
                                         (v_draft ->> 'revision')::int, md5(p_request_id::text || ':link')::uuid);
  return v_draft || '{"created": true}';
end;
$function$
