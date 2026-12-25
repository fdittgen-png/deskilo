-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_upload_store_v1(p_workspace_id uuid, p_user_id uuid, p_file_name text, p_content text, p_source_xml text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_bytes bytea := decode(p_content, 'base64');
  v_hash text := encode(sha256(v_bytes), 'hex');
  v_doc record;
begin
  if not exists (
       select 1 from public.members m
        where m.workspace_id = p_workspace_id and m.user_id = p_user_id and m.status = 'active'
          and public.member_has_permission(m.id, 'approveExpenses') and public.member_has_permission(m.id, 'viewFinances')) then
    raise exception 'not allowed to upload a supplier''s invoice' using errcode = 'DKN01';
  end if;
  if not public.feature_effective(p_workspace_id, 'einvoiceCustomerDelivery') then
    raise exception 'e-invoicing is switched off in this space' using errcode = 'DKI14', detail = 'feature_off';
  end if;
  insert into public.einvoice_deliveries
    (workspace_id, provider, account_hash, flow_id, document_hash, file_name, file_type, source_bytes, source_xml, state, reason)
  select p_workspace_id, 'upload', repeat('0', 64), v_hash, v_hash, coalesce(p_file_name, ''), 'pdf', v_bytes, p_source_xml,
         case when p_source_xml is null then 'unreadable' else 'waiting' end, case when p_source_xml is null then 'no_data' end
   where not exists (select 1 from public.einvoice_deliveries d where d.workspace_id = p_workspace_id and d.document_hash = v_hash)
  on conflict (workspace_id, provider, account_hash, flow_id) do nothing;
  -- the platform's copy can have come after an upload: whoever sends the file again finds the row it found before
  select d.id, d.state, d.reason into strict v_doc from public.einvoice_deliveries d
   where d.workspace_id = p_workspace_id and d.document_hash = v_hash
   order by (d.provider = 'upload') desc, d.account_hash collate "C", d.flow_id collate "C"
   limit 1;
  return jsonb_build_object('delivery_id', v_doc.id, 'state', v_doc.state, 'reason', v_doc.reason);
end;
$function$
