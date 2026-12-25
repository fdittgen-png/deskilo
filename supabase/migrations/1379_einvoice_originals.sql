-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (new functions, one more way in for a document, one more field in an answer; an app of the last release reads what a person
-- uploaded among the deliveries and passes over the field)
--
-- A supplier's invoice that a person uploads as a PDF has one reading and one place with those the platform hands over, and
-- the originals of both tables can be read one by one for an archive of the business.
--
--   * einvoice_deliveries takes the provider 'upload': no account, and the document's own hash as its flow id.
--   * einvoice_upload_store_v1 stores one for a person, whose rights it judges. send-e-invoice (the service role) calls
--     it. The job of the platform (einvoice_receive_*) asks for its own provider and account, and knows nothing of these.
--   * einvoice_delivery_file_v1 also answers whoever may export the business's data; einvoice_inbox_file_v1 is the same for
--     an entry of the inbox; einvoice_originals_v1 lists what there is to read, page by page, without a name or a content.
--   * einvoice_receiving_v1 also says whether receiving was ever on.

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

-- ── the originals ───────────────────────────────────────────────────────────────────────────────────────

-- Whether the caller may read a supplier's original of this business: whoever sees its finances or exports its data, and
-- no assistant.
create or replace function public.einvoice_may_read_original(p_workspace_id uuid)
returns boolean language sql stable security definer set search_path = '' as $fn$
  select not public.mcp_is_delegated()
     and (public.has_permission(p_workspace_id, 'viewFinances') or public.has_permission(p_workspace_id, 'exportData'));
$fn$;
revoke execute on function public.einvoice_may_read_original(uuid) from public, anon, authenticated;

-- The original of one document: {file_name, file_type, content_base64 (null when nothing usable came), source_xml (the
-- invoice's XML of a PDF, else null)}, for whoever sees the finances of its business or exports its data. Any other
-- caller hears what an unknown id hears.
-- restates 1371
create or replace function public.einvoice_delivery_file_v1(p_delivery_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $fn$
declare
  v_doc public.einvoice_deliveries;
begin
  select * into v_doc from public.einvoice_deliveries where id = p_delivery_id;
  if v_doc.id is null or not public.einvoice_may_read_original(v_doc.workspace_id) then
    raise exception 'unknown document' using errcode = 'DKN01';
  end if;
  -- encode breaks its lines, and a strict base64 reader refuses a line break
  return jsonb_build_object('file_name', v_doc.file_name, 'file_type', v_doc.file_type,
    'content_base64', translate(encode(v_doc.source_bytes, 'base64'), E'\n', ''), 'source_xml', v_doc.source_xml);
end;
$fn$;
revoke execute on function public.einvoice_delivery_file_v1(uuid) from public, anon;
grant execute on function public.einvoice_delivery_file_v1(uuid) to authenticated;

-- The original of one entry of the inbox: {kind: 'xml', syntax, source_xml}, the text exactly as it is stored, for the same
-- callers. Any other one hears what an unknown id hears.
create or replace function public.einvoice_inbox_file_v1(p_inbox_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $fn$
declare
  v_entry public.einvoice_inbox;
begin
  select * into v_entry from public.einvoice_inbox where id = p_inbox_id;
  if v_entry.id is null or not public.einvoice_may_read_original(v_entry.workspace_id) then
    raise exception 'unknown document' using errcode = 'DKN01';
  end if;
  return jsonb_build_object('kind', 'xml', 'syntax', v_entry.syntax, 'source_xml', v_entry.source_xml);
end;
$fn$;
revoke execute on function public.einvoice_inbox_file_v1(uuid) from public, anon;
grant execute on function public.einvoice_inbox_file_v1(uuid) to authenticated;

-- The originals a business holds, for whoever exports its data: the table and the id to read each by, and its kind, 'xml' or
-- 'pdf' (null for a file that is neither). A delivery of which nothing came has none and is left out. In a fixed order, a
-- page of p_limit (1 to 1000) after the line p_after_table and p_after_id name; both null begin the list.
create or replace function public.einvoice_originals_v1(
  p_workspace_id uuid, p_after_table text default null, p_after_id uuid default null, p_limit integer default 500)
returns table (record_table text, record_id uuid, kind text)
language plpgsql stable security definer set search_path = '' as $fn$
begin
  if public.mcp_is_delegated() or not public.has_permission(p_workspace_id, 'exportData') then
    raise exception 'the originals are listed for whoever exports the data of the business' using errcode = 'DKN01';
  end if;
  return query
  select o.t, o.id, o.k
    from (select 'einvoice_deliveries' collate "C" as t, d.id, d.file_type as k from public.einvoice_deliveries d
           where d.workspace_id = p_workspace_id and d.source_bytes is not null
          union all
          select 'einvoice_inbox' collate "C", i.id, 'xml' from public.einvoice_inbox i where i.workspace_id = p_workspace_id) o
   where p_after_table is null or p_after_id is null or (o.t, o.id) > (p_after_table, p_after_id)
   order by o.t, o.id
   limit least(greatest(coalesce(p_limit, 500), 1), 1000);
end;
$fn$;
revoke execute on function public.einvoice_originals_v1(uuid, text, uuid, integer) from public, anon;
grant execute on function public.einvoice_originals_v1(uuid, text, uuid, integer) to authenticated;

comment on column public.einvoice_deliveries.source_bytes is
  'The original as received; read through einvoice_delivery_file_v1, listed by einvoice_originals_v1. Null where nothing usable came: the state is then unreadable.';

-- ── was receiving ever on ───────────────────────────────────────────────────────────────────────────────

-- How receiving stands: {receiving, ever_on, last_success_at, last_error: null | {kind, status}}, for whoever manages the
-- integrations or sees the finances. Only turning it on writes the business's row, so the row says that it was on once.
-- restates 1371
create or replace function public.einvoice_receiving_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $fn$
declare
  v_state public.einvoice_receive_states;
begin
  if public.mcp_is_delegated()
     or not (public.has_permission(p_workspace_id, 'manageIntegrations') or public.has_permission(p_workspace_id, 'viewFinances')) then
    raise exception 'how receiving stands is for whoever manages the integrations or sees the finances' using errcode = 'DKN01';
  end if;
  select * into v_state from public.einvoice_receive_states where workspace_id = p_workspace_id;
  return jsonb_build_object('receiving', coalesce(v_state.receiving, false), 'ever_on', v_state.workspace_id is not null,
                            'last_success_at', v_state.last_success_at, 'last_error', v_state.last_error);
end;
$fn$;
revoke execute on function public.einvoice_receiving_v1(uuid) from public, anon;
grant execute on function public.einvoice_receiving_v1(uuid) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1379);
