-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A supplier's invoice uploaded as a PDF stands beside the delivered ones and is filed as they are: who may, the same file
-- twice, the platform's copy before and after it, an XML uploaded before, what the job knows of it, a copy of the business
-- and its deletion. Rolled back.
begin;
select plan(39);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select ('00000000-0000-4000-8000-0010000000' || lpad(n::text, 2, '0'))::uuid
$f$;
-- Signs a person in; p_client is the assistant's client id of a delegated token.
create or replace function pg_temp.as_user(p_user int, p_client text default null) returns void language sql as $f$
  select set_config('request.jwt.claims', jsonb_strip_nulls(jsonb_build_object(
    'sub', pg_temp.u(p_user), 'role', 'authenticated', 'client_id', p_client))::text, true),
         set_config('request.jwt.claim.sub', pg_temp.u(p_user)::text, true)
$f$;

do $seed$
declare
  n int;
begin
  -- 1 owns business A, 2 is a plain member of A, 3 owns business B, 4 left A
  for n in 1..4 loop
    insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
    values (pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
            'originals' || n || '@example.test', '', now(), now(), now());
  end loop;
  for n in 11..12 loop
    insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, role_permissions, feature_flags)
    values (pg_temp.u(n), 'Originals ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(case n when 12 then 3 else 1 end),
            '{"member": []}', '{"standaloneInvoicing": true, "invoicing": true, "purchases": true, "einvoiceCustomerDelivery": true}');
  end loop;
  insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
    (pg_temp.u(21), pg_temp.u(11), pg_temp.u(1), true, true, 'active'),
    (pg_temp.u(22), pg_temp.u(11), pg_temp.u(2), false, false, 'active'),
    (pg_temp.u(23), pg_temp.u(12), pg_temp.u(3), true, true, 'active'),
    (pg_temp.u(24), pg_temp.u(11), pg_temp.u(4), false, true, 'exited')
  on conflict do nothing;
end;
$seed$;

-- The file of a document by its number: a PDF with every byte there is, zero bytes among them.
create or replace function pg_temp.pdf(p_doc int) returns bytea language sql as $f$
  select convert_to('%PDF-1.7 ' || p_doc || E'\n', 'UTF8') || (select string_agg(set_byte('\x00'::bytea, 0, n), ''::bytea order by n) from generate_series(0, 255) n)
$f$;
-- A person uploads a document, as send-e-invoice stores it: the state, the reason and whether its row is the one of p_same.
create or replace function pg_temp.upload(p_doc int, p_xml text default '<cii/>', p_user int default 1, p_ws int default 11) returns jsonb language sql as $f$
  select public.einvoice_upload_store_v1(pg_temp.u(p_ws), pg_temp.u(p_user), p_doc || '.pdf', encode(pg_temp.pdf(p_doc), 'base64'), p_xml)
$f$;
create or replace function pg_temp.said(p_answer jsonb) returns text language sql as $f$
  select concat_ws(' ', p_answer ->> 'state', p_answer ->> 'reason')
$f$;
-- The platform hands the document over, as the job stores it under its lease.
create or replace function pg_temp.deliver(p_doc int, p_flow text) returns text language sql as $f$
  select public.einvoice_receive_store_v1(pg_temp.u(11), pg_temp.u(90), p_flow, 'platform.pdf', 'pdf', encode(pg_temp.pdf(p_doc), 'base64'), '<cii/>', null, null)
$f$;
-- The rows that hold the document's bytes in business A, by their way in.
create or replace function pg_temp.rows_of(p_doc int, p_ws int default 11) returns text language sql as $f$
  select string_agg(d.provider, ' ' order by d.provider collate "C") from public.einvoice_deliveries d
   where d.workspace_id = pg_temp.u(p_ws) and d.document_hash = encode(sha256(pg_temp.pdf(p_doc)), 'hex')
$f$;
create or replace function pg_temp.parsed(p_number text) returns jsonb language sql as $f$
  select jsonb_build_object('number', p_number, 'issue_date', '2026-12-01', 'document_type', '380', 'currency', 'EUR', 'supplier_name', 'Fournil SARL',
    'supplier_vat_id', 'FR83404833048', 'net_cents', 10000, 'tax_cents', 2000, 'gross_cents', 12000)
$f$;
create or replace function pg_temp.may(p_rights jsonb) returns void language sql as $f$
  update public.workspaces set role_permissions = jsonb_build_object('member', p_rights) where id = pg_temp.u(11)
$f$;
create or replace function pg_temp.feature(p_on boolean) returns void language sql as $f$
  update public.workspaces set feature_flags = feature_flags || jsonb_build_object('einvoiceCustomerDelivery', p_on) where id = pg_temp.u(11)
$f$;

-- ── a PDF uploaded by hand ──
select is(pg_temp.said(pg_temp.upload(31)), 'waiting', 'a PDF with its data waits, as a delivered one does');
select is((select concat_ws('|', d.provider, d.flow_id = d.document_hash, d.document_hash = encode(sha256(pg_temp.pdf(31)), 'hex'),
                            d.source_bytes = pg_temp.pdf(31), d.file_name, d.file_type, d.source_xml, d.inbox_id is null)
             from public.einvoice_deliveries d where d.workspace_id = pg_temp.u(11)),
  'upload|t|t|t|31.pdf|pdf|<cii/>|t', 'its row has a way in of its own, is known by its hash and keeps the original');
select is(pg_temp.said(pg_temp.upload(32, null)), 'unreadable no_data', 'a PDF without data is kept and unreadable, with the reason the app words already');
select is(pg_temp.upload(31, null) ->> 'delivery_id', pg_temp.upload(31) ->> 'delivery_id', 'the same file twice is the same delivery');
select is(pg_temp.rows_of(31), 'upload', 'and stands once');
select is(pg_temp.said(pg_temp.upload(31, null)), 'waiting', 'what stands is not read down by a second upload');
select throws_ok($$insert into public.einvoice_deliveries (workspace_id, provider, account_hash, flow_id, document_hash, file_type, source_bytes, source_xml)
  values (pg_temp.u(11), 'upload', repeat('0', 64), 'another', encode(sha256('x'), 'hex'), 'pdf', 'x', '<cii/>')$$, '23514', null,
  'an uploaded document is known by nothing but its hash');

-- ── who may ──
select pg_temp.may('["approveExpenses"]');
select throws_ok($$select pg_temp.upload(33, p_user => 2)$$, 'DKN01', null, 'who approves expenses and does not see the finances uploads nothing');
select pg_temp.may('["viewFinances"]');
select throws_ok($$select pg_temp.upload(33, p_user => 2)$$, 'DKN01', null, 'who sees the finances and does not approve expenses neither');
select pg_temp.may('["issueInvoices", "manageIntegrations", "exportData"]');
select throws_ok($$select pg_temp.upload(33, p_user => 2)$$, 'DKN01', null, 'nor does any other right of this function help');
select pg_temp.may('["approveExpenses", "viewFinances"]');
select is(pg_temp.said(pg_temp.upload(33, p_user => 2)), 'waiting', 'both rights together do');
select throws_ok($$select pg_temp.upload(34, p_user => 4)$$, 'DKN01', null, 'who left the business uploads nothing');
select throws_ok($$select pg_temp.upload(34, p_user => 3)$$, 'DKN01', null, 'nor does the owner of another business');
select throws_ok($$select public.einvoice_upload_store_v1(pg_temp.u(11), null, '', encode(pg_temp.pdf(34), 'base64'), null)$$, 'DKN01', null, 'nor does nobody');
select pg_temp.as_user(1);
select throws_ok($$select pg_temp.upload(34, p_user => 3)$$, 'DKN01', null, 'the person named is judged, not the one signed in');
select is(pg_temp.rows_of(34), null, 'none of them left a row');
select pg_temp.feature(false);
select throws_ok($$select pg_temp.upload(34)$$, 'DKI14', null, 'with e-invoicing off nothing is stored');
select pg_temp.feature(true);
select is((select string_agg(r.role, ' ' order by r.role collate "C") from unnest(array['anon', 'authenticated', 'service_role']) r(role)
            where has_function_privilege(r.role, 'public.einvoice_upload_store_v1(uuid, uuid, text, text, text)', 'execute')),
  'service_role', 'only the function of the server calls it');
select is(pg_temp.said(pg_temp.upload(31, p_user => 3, p_ws => 12)), 'waiting', 'another business uploads the same file for itself');
select isnt(pg_temp.upload(31, p_user => 3, p_ws => 12) ->> 'delivery_id', pg_temp.upload(31) ->> 'delivery_id', 'and has a delivery of its own');

-- ── the platform's copy ──
select is(public.einvoice_receiving_v1(pg_temp.u(11)) ->> 'receiving', 'false', 'an upload turns no receiving on');
select is((select count(*)::int from public.einvoice_receive_states), 0, 'and writes nothing of the job''s state');
do $lease$
begin
  insert into public.einvoice_receive_states (workspace_id, receiving, receiving_since, account_hash, lease_token, lease_until, read_position)
  values (pg_temp.u(11), true, now(), repeat('a', 64), pg_temp.u(90), now() + interval '1 hour', '2026-12-01T00:00:00Z');
end;
$lease$;
select is(public.einvoice_receive_known_v1(pg_temp.u(11), pg_temp.u(90), array[encode(sha256(pg_temp.pdf(31)), 'hex')]), '{}'::text[],
  'the job does not take an uploaded document for a flow it has read');
select is(pg_temp.deliver(35, 'flow-35'), 'stored', 'the platform hands a document over');
select is(pg_temp.upload(35) ->> 'delivery_id', (select id::text from public.einvoice_deliveries where flow_id = 'flow-35'), 'uploaded afterwards, its delivery is the answer');
select is(pg_temp.rows_of(35), 'fr_pa', 'and it is not stored twice');
select is(pg_temp.deliver(31, 'flow-31'), 'stored', 'a document uploaded first is taken from the platform too, under its flow');
select is(pg_temp.rows_of(31), 'fr_pa upload', 'the upload stays beside it as it was');
select is((select d.provider from public.einvoice_deliveries d where d.id = (pg_temp.upload(31) ->> 'delivery_id')::uuid), 'upload', 'a further upload still finds the first one');
select is((select concat_ws('|', read_position = '2026-12-01T00:00:00Z', undelivered, search_cursor is null, lease_token = pg_temp.u(90))
             from public.einvoice_receive_states where workspace_id = pg_temp.u(11)), 't|{}|t|t', 'and an upload moves nothing of how far the account was read');

-- ── filed as a delivered one ──
do $xml$
begin
  perform public.ingest_einvoice(pg_temp.u(11), 'cii', '<cii n="36"/>', pg_temp.parsed('X-36'));
end;
$xml$;
select is(pg_temp.said(pg_temp.upload(36, '<cii n="36"/>')), 'waiting', 'a PDF whose XML was uploaded by hand before waits first');
select is((select public.einvoice_delivery_file_into_inbox_v1((pg_temp.upload(36) ->> 'delivery_id')::uuid, 'cii', pg_temp.parsed('X-36')) ->> 'inbox_id'),
  (select id::text from public.einvoice_inbox where invoice_number = 'X-36'), 'and is filed under the entry that XML has');
select is(public.einvoice_delivery_file_into_inbox_v1((pg_temp.upload(31) ->> 'delivery_id')::uuid, 'cii', pg_temp.parsed('X-31')) ->> 'state', 'filed', 'an upload is filed');
select is((select public.einvoice_delivery_file_into_inbox_v1(d.id, 'cii', pg_temp.parsed('X-31')) ->> 'inbox_id' from public.einvoice_deliveries d where d.flow_id = 'flow-31'),
  (select id::text from public.einvoice_inbox where invoice_number = 'X-31'), 'and the platform''s copy of it under the same entry, not a second one');
select is(pg_temp.said(pg_temp.upload(31)), 'filed', 'uploaded again it says that it is filed');

-- ── a copy of the business, and its end ──
select is((select count(*)::int from public.einvoice_deliveries where workspace_id = pg_temp.u(11)), 6, 'the business holds six documents');
do $twin$
begin
  perform set_config('t.twin', public.create_workspace_twin(pg_temp.u(11))::text, true);
end;
$twin$;
select is((select count(*)::int from public.einvoice_deliveries where workspace_id = current_setting('t.twin')::uuid), 0, 'a copy of the business holds none of them');
alter table public.members disable trigger members_protect_last_owner;  -- the business goes with its last owner
do $end$
begin
  delete from public.workspaces where id = pg_temp.u(11);
end;
$end$;
select is((select string_agg(distinct d.provider, ' ') from public.einvoice_deliveries d where d.workspace_id = pg_temp.u(11)), null, 'with the business its documents are gone');
select is(pg_temp.rows_of(31, 12), 'upload', 'those of another business stay');

select * from finish();
rollback;
