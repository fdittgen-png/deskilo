-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A supplier's invoice uploaded as a PDF stands beside the delivered ones and is filed as they are: who may, the same file
-- twice, the platform's copy before and after it, an XML uploaded before, what the job knows of it, a copy of the business
-- and its deletion. Then the originals: one reader for each table, byte for byte, the list an archive is made from, and
-- whether receiving was ever on. Rolled back.
begin;
select plan(77);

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
            '{"member": []}', '{"standaloneInvoicing": true, "invoicing": true, "purchases": true, "einvoiceCustomerDelivery": true, "environmentPairs": true}');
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

-- ── the originals, for an archive ──
-- An XML in ISO-8859-1, a file of no known type, and a document of which nothing came, as the platform's job left them.
create or replace function pg_temp.latin() returns bytea language sql immutable as $f$
  select convert_to('<?xml version="1.0" encoding="ISO-8859-1"?>' || E'\r\n<cii>Caf', 'UTF8') || '\xe9'::bytea || convert_to('</cii>', 'UTF8')
$f$;
do $kinds$
begin
  insert into public.einvoice_deliveries (id, workspace_id, provider, account_hash, flow_id, document_hash, file_name, file_type, source_bytes, state, reason) values
    (pg_temp.u(51), pg_temp.u(11), 'fr_pa', repeat('a', 64), 'latin', encode(sha256(pg_temp.latin()), 'hex'), 'Fournil SARL 7731.xml', 'xml', pg_temp.latin(), 'waiting', null),
    (pg_temp.u(52), pg_temp.u(11), 'fr_pa', repeat('a', 64), 'zip', encode(sha256('PK'), 'hex'), 'x.zip', null, 'PK', 'unreadable', 'unknown_type'),
    (pg_temp.u(53), pg_temp.u(11), 'fr_pa', repeat('a', 64), 'gone', null, 'gone.pdf', null, null, 'unreadable', 'not_available');
  -- a carriage return, a tab, a backslash, letters beyond ASCII and beyond the first plane, blanks at both ends
  insert into public.einvoice_inbox (id, workspace_id, syntax, document_hash, source_xml, invoice_number, issue_date, currency, supplier_name, net_cents, tax_cents, gross_cents)
  values (pg_temp.u(54), pg_temp.u(11), 'ubl', repeat('b', 64), E'\n<ubl a="1">\r\n\t"Caf' || chr(233) || '" \ ' || chr(8364) || chr(128196) || '</ubl> ',
          'O-54', '2026-12-01', 'EUR', 'Fournil SARL', 100, 20, 120);
  perform set_config('t.pdf', (pg_temp.upload(35) ->> 'delivery_id'), true);
end;
$kinds$;
-- The bytes a reader gives of a delivery; the code of its refusal instead.
create or replace function pg_temp.delivery(p_id uuid) returns text language plpgsql as $f$
begin
  return encode(decode(public.einvoice_delivery_file_v1(p_id) ->> 'content_base64', 'base64'), 'hex');
exception when sqlstate 'DKN01' then return 'DKN01 ' || sqlerrm;
end
$f$;
create or replace function pg_temp.inbox(p_id uuid) returns text language plpgsql as $f$
begin
  return public.einvoice_inbox_file_v1(p_id) ->> 'source_xml';
exception when sqlstate 'DKN01' then return 'DKN01 ' || sqlerrm;
end
$f$;
-- The list as one text, read page by page as an archive reads it.
create or replace function pg_temp.list(p_page int, p_ws int default 11) returns text language plpgsql as $f$
declare
  v_table text; v_id uuid; v_row record; v_seen int; v_all text[] := '{}';
begin
  loop
    v_seen := 0;
    for v_row in select * from public.einvoice_originals_v1(pg_temp.u(p_ws), v_table, v_id, p_page) loop
      v_seen := v_seen + 1; v_table := v_row.record_table; v_id := v_row.record_id;
      v_all := v_all || concat_ws(' ', v_table, v_id, coalesce(v_row.kind, '-'));
    end loop;
    exit when v_seen < p_page;
  end loop;
  return array_to_string(v_all, E'\n');
exception when sqlstate 'DKN01' then return 'DKN01';
end
$f$;
select pg_temp.as_user(2);
select pg_temp.may('["viewFinances"]');
select is(pg_temp.delivery(pg_temp.u(51)), encode(pg_temp.latin(), 'hex'), 'who sees the finances reads a delivered file in ISO-8859-1 byte for byte');
select is(pg_temp.delivery(current_setting('t.pdf')::uuid), encode(pg_temp.pdf(35), 'hex'), 'and a PDF with zero bytes');
select is(pg_temp.inbox(pg_temp.u(54)), (select source_xml from public.einvoice_inbox where id = pg_temp.u(54)), 'and the text of an inbox entry as it is stored');
select is(pg_temp.list(100), 'DKN01', 'but has no list of all of them');
select pg_temp.may('["exportData"]');
select is(pg_temp.delivery(pg_temp.u(51)), encode(pg_temp.latin(), 'hex'), 'who exports the data and sees no finances reads the same file');
select is(pg_temp.delivery(current_setting('t.pdf')::uuid), encode(pg_temp.pdf(35), 'hex'), 'and the PDF');
select is(pg_temp.inbox(pg_temp.u(54)), (select source_xml from public.einvoice_inbox where id = pg_temp.u(54)), 'and the inbox entry');
select is((select string_agg(k, ' ' order by k collate "C") from jsonb_object_keys(public.einvoice_delivery_file_v1(pg_temp.u(51))) k),
  'content_base64 file_name file_type source_xml', 'the answer for a delivery has the fields it had');
select is(public.einvoice_inbox_file_v1(pg_temp.u(54)) - 'source_xml', '{"kind": "xml", "syntax": "ubl"}'::jsonb, 'that of an inbox entry says what kind of file it is');
select pg_temp.may('["approveExpenses", "issueInvoices", "manageIntegrations"]');
select is(pg_temp.delivery(pg_temp.u(51)), 'DKN01 unknown document', 'without one of the two rights a delivery is unknown');
select is(pg_temp.inbox(pg_temp.u(54)), 'DKN01 unknown document', 'and so is an inbox entry');
select is(pg_temp.list(100), 'DKN01', 'and the list is refused');
select pg_temp.as_user(3);
select is(pg_temp.delivery(pg_temp.u(51)) || '|' || pg_temp.inbox(pg_temp.u(54)), 'DKN01 unknown document|DKN01 unknown document', 'another business hears the same');
select is(pg_temp.delivery(pg_temp.u(99)) || '|' || pg_temp.inbox(pg_temp.u(99)), 'DKN01 unknown document|DKN01 unknown document', 'as for an id that does not exist');
select is(pg_temp.list(100), 'DKN01', 'and lists nothing of it');
select is(pg_temp.list(100, 12), 'einvoice_deliveries ' || (select id from public.einvoice_deliveries where workspace_id = pg_temp.u(12)) || ' pdf', 'its own list names its own document only');
select pg_temp.as_user(1, 'assistant');
select is(pg_temp.delivery(pg_temp.u(51)) || '|' || pg_temp.inbox(pg_temp.u(54)), 'DKN01 unknown document|DKN01 unknown document', 'an assistant reads no original');
select is(pg_temp.list(100), 'DKN01', 'and has no list');
select pg_temp.as_user(2);
select pg_temp.may('["exportData"]');
select is(pg_temp.list(100),
  (select string_agg(x.line, E'\n' order by x.line collate "C") from (
     select concat_ws(' ', 'einvoice_deliveries', d.id, coalesce(d.file_type, '-')) from public.einvoice_deliveries d where d.workspace_id = pg_temp.u(11) and d.source_bytes is not null
     union all select concat_ws(' ', 'einvoice_inbox', i.id, 'xml') from public.einvoice_inbox i where i.workspace_id = pg_temp.u(11)) x(line)),
  'the list names every original of both tables, in one order');
select is((select count(*)::int from regexp_split_to_table(pg_temp.list(100), E'\n')), 11, 'eleven of them');
select ok(position(pg_temp.u(52) || ' -' in pg_temp.list(100)) > 0, 'a file that is neither XML nor PDF has its line, without a kind');
select ok(position(pg_temp.u(53)::text in pg_temp.list(100)) = 0, 'a document of which nothing came has no original to list');
select is(pg_temp.list(n), pg_temp.list(100), 'in pages of ' || n || ' it is the same list') from unnest(array[1, 2, 3, 11]) n;
select is((select count(*)::int from public.einvoice_originals_v1(pg_temp.u(11), null, null, 0)), 1, 'a page has one line at least');
select is((select count(*)::int from public.einvoice_originals_v1(pg_temp.u(11), 'einvoice_inbox', 'ffffffff-ffff-ffff-ffff-ffffffffffff')), 0, 'and after the last one none');
select is((select string_agg(k, ' ' order by k collate "C") from public.einvoice_originals_v1(pg_temp.u(11), null, null, 1) o, jsonb_object_keys(to_jsonb(o)) k),
  'kind record_id record_table', 'no line carries a sender''s file name or a content');
select ok(public.export_workspace_records(pg_temp.u(11))::text !~ '"source_(bytes|xml)"', 'the records'' JSON still leaves the files out');
select is((select string_agg(f.name || ' ' || r.role, ', ' order by f.name collate "C", r.role collate "C")
             from unnest(array['einvoice_delivery_file_v1(uuid)', 'einvoice_inbox_file_v1(uuid)', 'einvoice_originals_v1(uuid, text, uuid, integer)']) f(name),
                  unnest(array['anon', 'authenticated']) r(role) where has_function_privilege(r.role, 'public.' || f.name, 'execute')),
  'einvoice_delivery_file_v1(uuid) authenticated, einvoice_inbox_file_v1(uuid) authenticated, einvoice_originals_v1(uuid, text, uuid, integer) authenticated',
  'who is not signed in calls none of the three');

-- ── was receiving ever on ──
select pg_temp.as_user(3);
select is(public.einvoice_receiving_v1(pg_temp.u(12)) -> 'ever_on', 'false', 'a business that never turned receiving on hears so, whatever another one did');
do $off$
begin
  perform public.set_einvoice_receiving_v1(pg_temp.u(12), false);
end;
$off$;
select is(public.einvoice_receiving_v1(pg_temp.u(12)) -> 'ever_on', 'false', 'turning off what was never on changes nothing of it');
do $on$
begin
  insert into public.einvoice_credentials (workspace_id, provider, config)
  values (pg_temp.u(12), 'fr_pa', '{"base_url": "https://b.example/flow", "token_url": "https://b.example/token", "client_id": "b", "client_secret": "b"}');
  perform public.set_einvoice_receiving_v1(pg_temp.u(12), true);
end;
$on$;
select is(public.einvoice_receiving_v1(pg_temp.u(12)) - 'last_success_at' - 'last_error', '{"receiving": true, "ever_on": true}'::jsonb, 'turned on it is on, and was');
do $off$
begin
  perform public.set_einvoice_receiving_v1(pg_temp.u(12), false);
end;
$off$;
select is(public.einvoice_receiving_v1(pg_temp.u(12)) - 'last_success_at' - 'last_error', '{"receiving": false, "ever_on": true}'::jsonb, 'turned off again it was on');
select is((select string_agg(k, ' ' order by k collate "C") from jsonb_object_keys(public.einvoice_receiving_v1(pg_temp.u(12))) k),
  'ever_on last_error last_success_at receiving', 'the other fields are there as before');
select pg_temp.as_user(1);

-- ── a copy of the business, and its end ──
select is((select count(*)::int from public.einvoice_deliveries where workspace_id = pg_temp.u(11)), 9, 'the business holds nine documents');
do $twin$
begin
  perform set_config('t.twin', public.create_workspace_twin(pg_temp.u(11))::text, true);
end;
$twin$;
select is((select count(*)::int from public.einvoice_deliveries where workspace_id = current_setting('t.twin')::uuid), 0, 'a copy of the business holds none of them');
select is((select count(*)::int from public.einvoice_originals_v1(current_setting('t.twin')::uuid)), 0, 'so its list is empty');
select is(public.einvoice_receiving_v1(current_setting('t.twin')::uuid) ->> 'ever_on', 'false', 'and it never received, though the business did');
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
