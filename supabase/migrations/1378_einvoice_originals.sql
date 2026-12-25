-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (a new function and one more way in for a document; an app of the last release reads what a person uploaded among the deliveries)
--
-- A supplier's invoice that a person uploads as a PDF has one reading and one place with those the platform hands over.
--
--   * einvoice_deliveries takes the provider 'upload': no account, and the document's own hash as its flow id.
--   * einvoice_upload_store_v1 stores one for a person, whose rights it judges. send-e-invoice (the service role) calls
--     it. The job of the platform (einvoice_receive_*) asks for its own provider and account, and knows nothing of these.

-- ── a PDF uploaded by hand ──────────────────────────────────────────────────────────────────────────────

alter table public.einvoice_deliveries drop constraint einvoice_deliveries_provider_check;
alter table public.einvoice_deliveries add constraint einvoice_deliveries_provider_check check (provider in ('fr_pa', 'upload'));
-- an upload belongs to no account and is known by its bytes alone
alter table public.einvoice_deliveries add constraint einvoice_deliveries_upload_by_hash
  check (provider <> 'upload' or (account_hash = repeat('0', 64) and flow_id is not distinct from document_hash));

comment on table public.einvoice_deliveries is
  'The suppliers'' invoices that a business''s e-invoicing platform handed over or a person uploaded as a PDF, each with the original as received. Written by the service role only.';
comment on column public.einvoice_deliveries.provider is
  'The way in: ''fr_pa'' for the platform with the standard interface, ''upload'' for a PDF a person uploaded.';
comment on column public.einvoice_deliveries.flow_id is 'The platform''s id of the document; of an upload its document_hash.';
comment on column public.einvoice_deliveries.account_hash is
  'SHA-256 of the base URL and the client id of the account the flow id belongs to, as in einvoice_receive_states; zeros for an upload, which has no account.';

-- Stores a PDF that p_user_id uploads and answers how it stands: {delivery_id, state, reason}. Whoever approves expenses
-- and sees the finances may, as for the filing, while e-invoicing is on. p_content is the file in base64, p_source_xml the
-- invoice's XML found in it; without one the document is kept as unreadable ('no_data'). A document that is there already,
-- uploaded or handed over by the platform, is not stored again and stays as it is: its delivery is the answer.
create or replace function public.einvoice_upload_store_v1(
  p_workspace_id uuid, p_user_id uuid, p_file_name text, p_content text, p_source_xml text)
returns jsonb language plpgsql volatile security definer set search_path = '' as $fn$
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
$fn$;
revoke execute on function public.einvoice_upload_store_v1(uuid, uuid, text, text, text) from public, anon, authenticated;
grant execute on function public.einvoice_upload_store_v1(uuid, uuid, text, text, text) to service_role;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1378);
