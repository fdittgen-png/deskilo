-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A document the platform handed over reaches the inbox: the kinds of document, the one that is another company's, the one
-- that is here already, a person's "all the same", the one nobody can read, the rights one by one, another business and a
-- copy of the business. Rolled back.
begin;
select plan(96);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select ('00000000-0000-4000-8000-0013740000' || lpad(n::text, 2, '0'))::uuid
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
  -- 1 owns business A, 2 is a plain member of A, 3 owns business B; A's site in Lyon has a number of its own
  for n in 1..3 loop
    insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
    values (pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
            'filing' || n || '@example.test', '', now(), now(), now());
  end loop;
  for n in 11..12 loop
    insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_id, legal_id, role_permissions, feature_flags)
    values (pg_temp.u(n), 'Filing ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(case n when 12 then 3 else 1 end),
            case n when 11 then 'FR40 303 265 045' else '' end, case n when 11 then '303 265 045 00014' else '' end,
            '{"member": []}', '{"standaloneInvoicing": true, "invoicing": true, "purchases": true, "einvoiceCustomerDelivery": true, "environmentPairs": true}');
  end loop;
  insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
    (pg_temp.u(21), pg_temp.u(11), pg_temp.u(1), true, true, 'active'),
    (pg_temp.u(22), pg_temp.u(11), pg_temp.u(2), false, false, 'active'),
    (pg_temp.u(23), pg_temp.u(12), pg_temp.u(3), true, true, 'active')
  on conflict do nothing;
  insert into public.sites (workspace_id, name, country_code, legal_id) values (pg_temp.u(11), 'Lyon', 'FR', '732 829 320 00074');
end;
$seed$;

-- One document as the platform's job stores it; its number is its id. A PDF comes with the XML found of it.
create or replace function pg_temp.deliver(p_doc int, p_bytes bytea, p_source_xml text default null, p_ws int default 11) returns void language sql as $f$
  insert into public.einvoice_deliveries (id, workspace_id, provider, account_hash, flow_id, document_hash, file_name, file_type, source_bytes, source_xml)
  values (pg_temp.u(p_doc), pg_temp.u(p_ws), 'fr_pa', repeat('a', 64), 'flow-' || p_doc, encode(sha256(p_bytes), 'hex'), p_doc || '.x',
          case when p_source_xml is null then 'xml' else 'pdf' end, p_bytes, p_source_xml)
$f$;
create or replace function pg_temp.deliver(p_doc int, p_xml text) returns void language sql as $f$
  select pg_temp.deliver(p_doc, convert_to(p_xml, 'UTF8'))
$f$;
-- What the app's parser read of a document.
create or replace function pg_temp.parsed(p_number text, p_supplier text default 'FR83404833048', p_buyer_vat text default '', p_buyer_legal text default '',
  p_more jsonb default '{}') returns jsonb language sql as $f$
  select jsonb_build_object('number', p_number, 'issue_date', '2026-12-01', 'due_date', '2026-12-31', 'document_type', '380', 'currency', 'EUR',
    'supplier_name', 'Fournil SARL', 'supplier_vat_id', p_supplier, 'supplier_endpoint', '', 'net_cents', 10000, 'tax_cents', 2000,
    'gross_cents', 12000, 'buyer_vat_id', p_buyer_vat, 'buyer_legal_id', p_buyer_legal) || p_more
$f$;
-- The answer in one line: the state, the reason, and the number of the inbox entry it names.
create or replace function pg_temp.said(p_answer jsonb) returns text language sql as $f$
  select concat_ws(' ', p_answer ->> 'state', p_answer ->> 'reason',
                   (select i.invoice_number from public.einvoice_inbox i where i.id = (p_answer ->> 'inbox_id')::uuid))
$f$;
create or replace function pg_temp.file(p_doc int, p_parsed jsonb, p_all boolean default false, p_syntax text default 'cii') returns text language sql as $f$
  select pg_temp.said(public.einvoice_delivery_file_into_inbox_v1(pg_temp.u(p_doc), p_syntax, p_parsed, p_all))
$f$;
create or replace function pg_temp.unreadable(p_doc int, p_reason text default 'missing_field') returns text language sql as $f$
  select pg_temp.said(public.einvoice_delivery_unreadable_v1(pg_temp.u(p_doc), p_reason))
$f$;
-- How the row stands, as the answer is written.
create or replace function pg_temp.stands(p_doc int) returns text language sql as $f$
  select concat_ws(' ', d.state, d.reason, i.invoice_number)
    from public.einvoice_deliveries d left join public.einvoice_inbox i on i.id = d.inbox_id where d.id = pg_temp.u(p_doc)
$f$;
create or replace function pg_temp.entries(p_ws int default 11) returns int language sql as $f$
  select count(*)::int from public.einvoice_inbox where workspace_id = pg_temp.u(p_ws)
$f$;
create or replace function pg_temp.may(p_rights jsonb) returns void language sql as $f$
  update public.workspaces set role_permissions = jsonb_build_object('member', p_rights) where id = pg_temp.u(11)
$f$;
create or replace function pg_temp.read_as(p_role text, p_sql text) returns text language plpgsql as $f$
declare
  v_out text;
begin
  perform set_config('role', p_role, true);
  execute p_sql into v_out;
  perform set_config('role', 'none', true);
  return v_out;
exception when insufficient_privilege then
  perform set_config('role', 'none', true);
  return sqlstate;
end
$f$;

select pg_temp.as_user(1);

-- ── the kinds of document ──
select pg_temp.deliver(31, '<cii n="31"/>');
select is(pg_temp.file(31, pg_temp.parsed('C-1', p_buyer_vat => 'FR40303265045')), 'filed C-1', 'a CII is filed');
select is(pg_temp.stands(31), 'filed C-1', 'and stands so');
select is((select concat_ws('|', syntax, source_xml, document_hash = encode(sha256('<cii n="31"/>'::bytea), 'hex'), document_type, issue_date, due_date,
                            currency, supplier_name, supplier_vat_id, net_cents, tax_cents, gross_cents, status)
             from public.einvoice_inbox where invoice_number = 'C-1'),
  'cii|<cii n="31"/>|t|380|2026-12-01|2026-12-31|EUR|Fournil SARL|FR83404833048|10000|2000|12000|received',
  'the entry holds the server''s own document and what was read of it; nothing is decided');
select is((select count(*)::int from public.suppliers where workspace_id = pg_temp.u(11)), 1, 'its supplier is known now, as after an upload by hand');
select is((select count(*)::int from public.purchase_documents where workspace_id = pg_temp.u(11))
        + (select count(*)::int from public.events where workspace_id = pg_temp.u(11) and type = 'expense'), 0, 'no purchase and no expense was made');
select pg_temp.deliver(32, '<ubl n="32"/>');
select is(pg_temp.file(32, pg_temp.parsed('U-1'), p_syntax => 'ubl'), 'filed U-1', 'a UBL is filed');
select is((select syntax from public.einvoice_inbox where invoice_number = 'U-1'), 'ubl', 'as a UBL');
select pg_temp.deliver(33, '%PDF-33'::bytea, '<cii n="33"/>');
select is(pg_temp.file(33, pg_temp.parsed('P-1')), 'filed P-1', 'a PDF is filed');
select is((select source_xml from public.einvoice_inbox where invoice_number = 'P-1'), '<cii n="33"/>', 'by the XML found of it');
select pg_temp.deliver(34, '<cii n="34"/>');
select is(pg_temp.file(34, pg_temp.parsed('CN-1', p_more => '{"document_type": "381"}')), 'filed CN-1', 'a credit note is filed');
select is((select document_type from public.einvoice_inbox where invoice_number = 'CN-1'), '381', 'as one');
select pg_temp.deliver(35, '\xefbbbf'::bytea || '<cii n="35"/>'::bytea);
select is(pg_temp.file(35, pg_temp.parsed('B-1')), 'filed B-1', 'a file with a byte order mark is filed');
select is((select source_xml from public.einvoice_inbox where invoice_number = 'B-1'), '<cii n="35"/>', 'without the mark, as the app reads a file');
select pg_temp.deliver(36, '<?xml version="1.0" encoding="ISO-8859-1"?><cii n="'::bytea || '\xe9'::bytea || '"/>'::bytea);
select is(pg_temp.file(36, pg_temp.parsed('L-1')), 'filed L-1', 'a file in Latin 1 is filed');
select ok((select source_xml like '%<cii n="é"/>' from public.einvoice_inbox where invoice_number = 'L-1'), 'with its letters');

-- ── what no app can file ──
select pg_temp.deliver(37, '\xfffe3c006300'::bytea);
select is(pg_temp.file(37, pg_temp.parsed('X-1')), 'unreadable encoding', 'a file whose letters the server cannot read is unreadable');
select pg_temp.deliver(38, '<?xml version="1.0" encoding="nobody-knows"?><cii/>');
select is(pg_temp.file(38, pg_temp.parsed('X-1')), 'unreadable encoding', 'so is one in an encoding nobody knows');
select pg_temp.deliver(69, '<?xml version="1.0" encoding="ISO-8859-1"?>'::bytea || '\x00'::bytea);
select is(pg_temp.file(69, pg_temp.parsed('X-1')), 'unreadable encoding', 'and one with a zero byte in it');
select pg_temp.deliver(39, '<cii>' || repeat('x', 5000000) || '</cii>');
select is(pg_temp.file(39, pg_temp.parsed('X-1')), 'unreadable too_large', 'one longer than the inbox takes says so');
select pg_temp.deliver(40, '<cii n="40"/>');
select is(pg_temp.file(40, pg_temp.parsed('X-1', p_more => '{"gross_cents": 12001}')), 'unreadable totals_differ',
  'net plus tax is not the gross: unreadable, as an upload by hand is refused');
select is(pg_temp.stands(40), 'unreadable totals_differ', 'and stands so');
select is(pg_temp.file(40, pg_temp.parsed('X-1')), 'unreadable totals_differ', 'asked again it answers the same');
select is(pg_temp.file(40, pg_temp.parsed('X-1'), true), 'unreadable totals_differ', 'and is not filed all the same');
select is(public.einvoice_delivery_file_v1(pg_temp.u(40)) ->> 'content_base64', encode('<cii n="40"/>'::bytea, 'base64'), 'its original stays openable');
select is((select count(*)::int from public.einvoice_inbox where invoice_number = 'X-1'), 0, 'none of them is in the inbox');
select pg_temp.deliver(41, '<not an invoice');
select throws_ok($$select pg_temp.unreadable(41, 'whatever')$$, 'DK409', NULL, 'a reason the app has no words for is refused');
select throws_ok($$select pg_temp.unreadable(41, null)$$, 'DK409', NULL, 'and none at all');
select is(pg_temp.unreadable(41, 'not_xml'), 'unreadable not_xml', 'the app says that it cannot read a document');
select is(pg_temp.unreadable(41, 'missing_field'), 'unreadable not_xml', 'the first reason stays');
select is(public.einvoice_delivery_file_v1(pg_temp.u(41)) ->> 'content_base64', encode('<not an invoice'::bytea, 'base64'), 'and the original stays openable');
select is(pg_temp.unreadable(31), 'filed C-1', 'a filed document stays filed');
do $all$
begin
  perform pg_temp.deliver(n, '<reason n="' || n || '"/>') from generate_series(42, 45) n;
end;
$all$;
select is((select string_agg(pg_temp.unreadable(41 + k.ordinality::int, k.key), ',' order by k.ordinality)
             from unnest(array['unsupported_root', 'missing_field', 'unknown_currency', 'too_many_decimals']) with ordinality k(key, ordinality)),
  'unreadable unsupported_root,unreadable missing_field,unreadable unknown_currency,unreadable too_many_decimals', 'every reason of the parser is taken');

-- ── another company's document ──
select pg_temp.deliver(46, '<cii n="46"/>');
select is(pg_temp.file(46, pg_temp.parsed('O-1', p_buyer_vat => 'FR83404833048')), 'set_aside other_company', 'another company''s VAT number: set aside');
select is(pg_temp.stands(46), 'set_aside other_company', 'and stands so');
select is((select count(*)::int from public.einvoice_inbox where invoice_number = 'O-1'), 0, 'not in the inbox');
select is(pg_temp.file(46, pg_temp.parsed('O-1')), 'set_aside other_company', 'asked again it answers the same, whatever is read of it now');
select pg_temp.deliver(47, '<cii n="47"/>');
select is(pg_temp.file(47, pg_temp.parsed('O-2', p_buyer_legal => '404 833 048')), 'set_aside other_company', 'another company''s SIREN: set aside');
select pg_temp.deliver(48, '<cii n="48"/>');
select is(pg_temp.file(48, pg_temp.parsed('O-3', p_buyer_vat => 'BE0403170701')), 'set_aside other_company', 'a VAT number of another country: set aside');
select pg_temp.deliver(49, '<cii n="49"/>');
select is(pg_temp.file(49, pg_temp.parsed('O-4', p_buyer_vat => 'fr 40 303 265 045', p_buyer_legal => '303265045')), 'filed O-4', 'the business''s own numbers, with spaces and in small letters');
select pg_temp.deliver(50, '<cii n="50"/>');
select is(pg_temp.file(50, pg_temp.parsed('O-5', p_buyer_legal => '30326504500022')), 'filed O-5', 'the SIRET of another address of the same company');
select pg_temp.deliver(51, '<cii n="51"/>');
select is(pg_temp.file(51, pg_temp.parsed('O-6', p_buyer_legal => '732829320')), 'filed O-6', 'the number of one of its sites');
update public.workspaces set vat_id = '' where id = pg_temp.u(11);
select pg_temp.deliver(52, '<cii n="52"/>');
select is(pg_temp.file(52, pg_temp.parsed('O-7', p_buyer_vat => 'FR40303265045')), 'filed O-7', 'a French VAT number contains the SIREN the business gave');
select pg_temp.deliver(53, '<cii n="53"/>');
select is(pg_temp.file(53, pg_temp.parsed('O-8', p_buyer_vat => 'BE0403170701')), 'filed O-8', 'nothing known of the business to compare with: no contradiction');
update public.workspaces set vat_id = 'FR40303265045' where id = pg_temp.u(11);
select pg_temp.deliver(54, '<cii n="54"/>'::bytea, p_ws => 12);
select pg_temp.as_user(3);
select is(pg_temp.file(54, pg_temp.parsed('O-9', p_buyer_vat => 'FR83404833048')), 'filed O-9', 'a business without a number of its own files what arrives');
select pg_temp.as_user(1);

select is(public.einvoice_own_company_v1(pg_temp.u(11), null, '303265045'), true, 'the platform''s account is this business''s, by its SIREN');
select is(public.einvoice_own_company_v1(pg_temp.u(11), null, '404833048'), false, 'or another company''s');
select is(public.einvoice_own_company_v1(pg_temp.u(12), null, '303265045'), null, 'or nobody can say');
select is(public.einvoice_own_company_v1(pg_temp.u(11), null, null), null, 'nor without a number');
select ok(has_function_privilege('service_role', 'public.einvoice_own_company_v1(uuid, text, text)', 'execute')
          and not has_function_privilege('authenticated', 'public.einvoice_own_company_v1(uuid, text, text)', 'execute'), 'only the server asks that');

-- ── all the same ──
select is(pg_temp.file(46, pg_temp.parsed('O-1', p_buyer_vat => 'FR83404833048'), true), 'filed O-1', 'a person files it all the same');
select is(pg_temp.stands(46), 'filed O-1', 'and it stands so, without its reason');
select is(pg_temp.file(46, pg_temp.parsed('O-1'), true), 'filed O-1', 'asked twice: the same answer');
select is((select count(*)::int from public.einvoice_inbox where invoice_number = 'O-1'), 1, 'and one entry');
select pg_temp.deliver(55, '<cii n="55"/>');
select is(pg_temp.file(55, pg_temp.parsed('O-10', p_buyer_vat => 'FR83404833048'), true), 'set_aside other_company',
  'a document nobody has looked at is judged first, whatever the app asks');

-- ── already here ──
select is(pg_temp.file(31, pg_temp.parsed('C-2')), 'filed C-1', 'a filed document is never filed again');
select pg_temp.deliver(56, '<cii n="56"/>');
select is(pg_temp.file(56, pg_temp.parsed('c - 1', 'fr 83 404 833 048')), 'set_aside already_here', 'the same supplier and invoice number as in the inbox: set aside');
select pg_temp.deliver(57, '<cii n="57"/>');
select is(pg_temp.file(57, pg_temp.parsed('C-1', '404833048')), 'set_aside already_here', 'by the SIREN as well');
select pg_temp.deliver(58, '<cii n="58"/>');
select is(pg_temp.file(58, pg_temp.parsed('C-1', 'FR40552100554')), 'filed C-1', 'another supplier''s invoice of that number is filed');
select pg_temp.deliver(59, '<cii n="59"/>');
select is(pg_temp.file(59, pg_temp.parsed('C-1', '')), 'filed C-1', 'a supplier without a number is compared by nothing else');
select pg_temp.deliver(60, '<cii n="60"/>');
select is(pg_temp.file(60, pg_temp.parsed('C-1', '')), 'filed C-1', 'not even with its own');
select is(pg_temp.file(56, pg_temp.parsed('c - 1'), true), 'filed c - 1', 'a person files it all the same');
insert into public.suppliers (id, workspace_id, supplier_number, name, tax_id_entered)
values (pg_temp.u(71), pg_temp.u(11), 'S-71', 'Typed by hand', '552 081 317');
insert into public.purchase_documents (id, workspace_id, kind, currency, submitter_member_id, payer_kind, supplier_id, original_reference)
values (pg_temp.u(72), pg_temp.u(11), 'bill', 'EUR', pg_temp.u(21), 'unpaid', pg_temp.u(71), 'Q-2026 / 7');
select pg_temp.deliver(61, '<cii n="61"/>');
select is(pg_temp.file(61, pg_temp.parsed('q-2026/7', 'FR03552081317')), 'set_aside already_here', 'a purchase with that supplier and number is here: set aside');
select pg_temp.deliver(62, '<cii n="62"/>');
select is(pg_temp.file(62, pg_temp.parsed('Q-2026/8', 'FR03552081317')), 'filed Q-2026/8', 'its next invoice is filed');
select is((select count(*)::int from public.purchase_documents where workspace_id = pg_temp.u(11)), 1, 'and no purchase was made of it');

-- ── the same document by hand ──
select isnt(public.ingest_einvoice(pg_temp.u(11), 'cii', '<cii n="63"/>', pg_temp.parsed('H-1')), null, 'a document is uploaded by hand');
select pg_temp.deliver(63, '<cii n="63"/>');
select set_config('t.entries', pg_temp.entries()::text, true) is not null as counted;
select is(pg_temp.file(63, pg_temp.parsed('H-1', p_buyer_vat => 'FR83404833048')), 'filed H-1', 'and arrives after: filed under that entry, whoever it names');
select is(pg_temp.entries(), current_setting('t.entries')::int, 'nothing is made twice');
select pg_temp.deliver(64, '%PDF-64'::bytea, '<cii n="63"/>');
select is(pg_temp.file(64, pg_temp.parsed('H-1')), 'filed H-1', 'the PDF of the same data as well');
select throws_ok($$select public.ingest_einvoice(pg_temp.u(11), 'cii', '<cii n="31"/>', pg_temp.parsed('C-1'))$$, 'DKI16',
  'this invoice is already in the inbox', 'what arrived first is refused by hand, in the words of before');
select pg_temp.deliver(65, '<cii n="65"/>');
select isnt(public.ingest_einvoice(pg_temp.u(11), 'cii', '<cii n="65"/>', pg_temp.parsed('H-2')), null, 'a waiting document is uploaded by hand');
select is(pg_temp.stands(65), 'waiting', 'the delivery waits still');
select is(pg_temp.file(65, pg_temp.parsed('H-2')), 'filed H-2', 'and is filed under it');
select isnt(public.ingest_einvoice(pg_temp.u(11), 'cii', '<cii n="66"/>', pg_temp.parsed('H-2', p_buyer_vat => 'FR83404833048')), null,
  'an upload by hand is compared with nothing, as before');
select throws_ok($$select public.ingest_einvoice(pg_temp.u(11), 'cii', '<cii n="67"/>', pg_temp.parsed('H-3', p_more => '{"tax_cents": 1}'))$$, 'DKI16',
  'net plus tax is not the gross amount', 'its other refusals are the same: the totals');
select throws_ok($$select public.ingest_einvoice(pg_temp.u(11), 'cii', '<cii n="67"/>', null)$$, 'DKI16',
  'the parsed invoice is missing', 'nothing read of it');
select pg_temp.deliver(68, '<cii n="68"/>');
select throws_ok($$select pg_temp.file(68, null)$$, 'DKI16', 'the parsed invoice is missing', 'nor is a delivery filed with nothing read of it');
select is(pg_temp.stands(68), 'waiting', 'it waits still');

-- ── the feature ──
update public.workspaces set feature_flags = feature_flags || '{"einvoiceCustomerDelivery": false}' where id = pg_temp.u(11);
select throws_ok($$select pg_temp.file(68, pg_temp.parsed('R-1'))$$, 'DKI14', NULL, 'nothing is filed while e-invoicing is off');
select throws_ok($$select pg_temp.unreadable(68)$$, 'DKI14', NULL, 'nor called unreadable');
select throws_ok($$select public.ingest_einvoice(pg_temp.u(11), 'cii', '<cii n="67"/>', pg_temp.parsed('H-3'))$$, 'DKI14',
  'e-invoicing is switched off in this space', 'an upload by hand hears what it heard');
update public.workspaces set feature_flags = feature_flags || '{"einvoiceCustomerDelivery": true}' where id = pg_temp.u(11);

-- ── the rights, one by one ──
select pg_temp.as_user(2);
select throws_ok($$select pg_temp.file(68, pg_temp.parsed('R-1'))$$, 'DKN01', 'unknown document', 'a member with neither right files nothing');
select pg_temp.may('["approveExpenses"]');
select throws_ok($$select pg_temp.file(68, pg_temp.parsed('R-1'))$$, 'DKN01', 'unknown document', 'approving expenses alone is not enough');
select throws_ok($$select pg_temp.unreadable(68)$$, 'DKN01', 'unknown document', 'nor for calling it unreadable');
select pg_temp.may('["viewFinances"]');
select throws_ok($$select pg_temp.file(68, pg_temp.parsed('R-1'))$$, 'DKN01', 'unknown document', 'nor seeing the finances alone');
select throws_ok($$select pg_temp.unreadable(68)$$, 'DKN01', 'unknown document', 'nor for calling it unreadable');
select is(pg_temp.read_as('authenticated', 'select count(id) from public.einvoice_deliveries where state in (''waiting'', ''set_aside'')'),
  '6', 'a plain read counts what waits and what is set aside');
select throws_ok($$select public.ingest_einvoice(pg_temp.u(11), 'cii', '<cii n="67"/>', pg_temp.parsed('H-3'))$$, 'DKN01',
  'not allowed to receive supplier invoices', 'an upload by hand hears what it heard');
select pg_temp.as_user(3);
select throws_ok($$select pg_temp.file(68, pg_temp.parsed('R-1'))$$, 'DKN01', 'unknown document', 'another business hears that it is unknown');
select throws_ok($$select public.einvoice_delivery_file_into_inbox_v1(gen_random_uuid(), 'cii', pg_temp.parsed('R-1'))$$, 'DKN01', 'unknown document', 'as for an id nobody has');
select throws_ok($$select pg_temp.unreadable(68)$$, 'DKN01', 'unknown document', 'and calls nothing unreadable');
select pg_temp.as_user(1, 'assistant');
select throws_ok($$select pg_temp.file(68, pg_temp.parsed('R-1'))$$, 'DKN01', 'unknown document', 'an assistant files nothing');
select throws_ok($$select pg_temp.unreadable(68)$$, 'DKN01', 'unknown document', 'and calls nothing unreadable');
select is(pg_temp.stands(68), 'waiting', 'after all that the document waits still');
select pg_temp.may('["approveExpenses", "viewFinances"]');
select pg_temp.as_user(2);
select is(pg_temp.file(68, pg_temp.parsed('R-1')), 'filed R-1', 'with both rights a member files it');
select is((select string_agg(p.proname, ',' order by p.proname collate "C") from pg_proc p
            where p.pronamespace = 'public'::regnamespace and has_function_privilege('authenticated', p.oid, 'execute')
              and p.proname in ('einvoice_delivery_file_into_inbox_v1', 'einvoice_delivery_unreadable_v1', 'ingest_einvoice', 'einvoice_inbox_take',
                                'einvoice_aside_reason', 'einvoice_company_keys', 'einvoice_delivery_xml', 'einvoice_delivery_open_to_file')),
  'einvoice_delivery_file_into_inbox_v1,einvoice_delivery_unreadable_v1,ingest_einvoice', 'a signed-in person may call three of these functions');

-- ── a copy of the business ──
select pg_temp.as_user(1);
select set_config('t.twin', public.create_workspace_twin(pg_temp.u(11))::text, true) is not null as copied;
select is((select count(*)::int from public.einvoice_deliveries where workspace_id = current_setting('t.twin')::uuid)
        + (select count(*)::int from public.einvoice_inbox where workspace_id = current_setting('t.twin')::uuid), 0,
  'a copy of the business holds neither a delivery nor a filed document');

select * from finish();
rollback;
