-- SPDX-License-Identifier: AGPL-3.0-or-later
-- An issued invoice reaches a linked customer as an entry of its inbox: as issued, with its lines, once, and the seller
-- hears only that it was delivered. Without the link both ways, or without purchases at the buyer, nothing is written. A
-- file of the same invoice and the delivery make one entry in either order. Rolled back.
begin;
select plan(73);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8001-%s', lpad(n::text, 12, '0'))::uuid
$f$;
-- a statement as user n (an assistant acting for them when p_client): its answer, or ERR and the code
create or replace function pg_temp.as_user(n int, p_sql text, p_client boolean default false) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')
    || case when p_client then '{"client_id": "assistant-linked"}'::jsonb else '{}'::jsonb end)::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    v := 'ERR ' || sqlstate;
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
-- user n delivers invoice p_inv
create or replace function pg_temp.deliver(n int, p_inv int, p_req int, p_client boolean default false) returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.deliver_linked_invoice_v1(%L, %L)::text', pg_temp.u(p_inv), pg_temp.u(p_req)), p_client)
$f$;
-- the entry of business 102 with this number
create or replace function pg_temp.entry(p_number text) returns public.einvoice_inbox language sql as $f$
  select i.* from public.einvoice_inbox i where i.workspace_id = pg_temp.u(102) and i.invoice_number = p_number order by i.origin, i.gross_cents limit 1
$f$;
-- a file with this note, and this account to pay to in its own element ('' for none)
create or replace function pg_temp.file(p_note text, p_iban text) returns text language sql as $f$
  select '<?xml version="1.0" encoding="UTF-8"?><Invoice xmlns="urn:oasis:names:specification:ubl:schema:xsd:Invoice-2"'
    || ' xmlns:cac="urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2"'
    || ' xmlns:cbc="urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2"><cbc:Note>' || p_note || '</cbc:Note>'
    || case when p_iban = '' then '' else '<cac:PaymentMeans><cac:PayeeFinancialAccount><cbc:ID>' || p_iban
         || '</cbc:ID></cac:PayeeFinancialAccount></cac:PaymentMeans>' end || '</Invoice>'
$f$;
-- the entry of that number that came as a file is matched with an expense of the buyer
create or replace function pg_temp.match(p_number text, p_event int) returns text language plpgsql as $f$
begin
  insert into public.events (id, workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (pg_temp.u(p_event), pg_temp.u(102), 'expense', 'created', pg_temp.u(202), pg_temp.u(202),
          '{"amount_cents": 12000, "category": "other", "note": "bill"}', 'pending');
  return pg_temp.as_user(2, format('select public.match_einvoice(%L, %L)::text', (select id from pg_temp.entry(p_number)), pg_temp.u(p_event)));
end $f$;
-- the buyer uploads a file of an invoice of the seller
create or replace function pg_temp.upload(p_number text, p_net int, p_tax int, p_vat text default 'DE123456789',
  p_iban text default 'DE89 3704 0044 0532 0130 00') returns text language sql as $f$
  select pg_temp.as_user(2, format('select public.ingest_einvoice(%L, ''ubl'', %L, %L)::text', pg_temp.u(102), pg_temp.file(p_number || p_net, p_iban),
    jsonb_build_object('number', p_number, 'issue_date', '2026-12-01', 'currency', 'EUR', 'supplier_name', 'Coworkonti GmbH',
      'supplier_vat_id', p_vat, 'net_cents', p_net, 'tax_cents', p_tax, 'gross_cents', p_net + p_tax)))
$f$;
-- an issued invoice of business 101 to member p_member, of one line per pair of net and rate
create or replace function pg_temp.issue(p_id int, p_number text, p_nets int[], p_pcts numeric[], p_member int default 301, p_credits int default null,
  p_vat text default 'DE123456789')
returns void language plpgsql as $f$
declare s int := case when p_credits is null then 1 else -1 end; v_lines jsonb; v_totals jsonb;
begin
  with l as (select n, net, pct, net + round(net * pct / 100.0)::int as gross from unnest(p_nets, p_pcts) with ordinality u(net, pct, n))
  select jsonb_agg(jsonb_build_object('kind', 'service', 'label', 'Position ' || n, 'quantity', 1, 'amount_cents', s * gross,
           'vat_percent', pct, 'supply', case when n = 2 then 'goods' else 'general' end, 'commercial', jsonb_build_object(
             'quantity', '2', 'unit', '{"code": "hour", "label": "h"}'::jsonb, 'supply', case when n = 2 then 'goods' else 'general' end,
             'unit_price', jsonb_build_object('amount', trim_scale(net / 200.0)::text, 'basis', 'net', 'base_quantity', '1'),
             'amounts', jsonb_build_object('net_minor', (s * net)::text, 'tax_minor', (s * (gross - net))::text))) order by n),
         jsonb_agg(jsonb_build_object('percent', pct, 'gross_cents', s * gross, 'net_cents', s * net, 'vat_cents', s * (gross - net)) order by n)
    into v_lines, v_totals from l;
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                               workspace_name, issuer_name, signature, period, kind, issued_at, due_on, vat_totals, parties, source, service_date, credit_of_invoice_id)
  values (pg_temp.u(p_id), pg_temp.u(101), pg_temp.u(p_member), pg_temp.u(201), p_number, 't', v_lines,
          (select sum((t ->> 'gross_cents')::int) from jsonb_array_elements(v_totals) t), 'EUR', 'Atelier Plume', 'Coworkonti', 'O', 'sig', null,
          'full', '2026-12-01 23:30:00+01', '2027-01-05', v_totals,
          jsonb_build_object('seller', jsonb_build_object('name', 'Coworkonti GmbH', 'vat_id', p_vat, 'country', 'DE')), 'standalone',
          '2026-12-01', case when p_credits is not null then pg_temp.u(p_credits) end);
end $f$;
-- the entries of business 102 with this number: way in, supplier and what is to be checked
create or replace function pg_temp.entries(p_number text) returns text language sql as $f$
  select string_agg(i.origin || ' ' || coalesce(right(i.supplier_id::text, 3), '-') || ' {' || array_to_string(i.check_reasons, ',') || '}', ' | ' order by i.origin collate "C")
    from public.einvoice_inbox i where i.workspace_id = pg_temp.u(102) and i.invoice_number = p_number
$f$;
-- every column of the entry of that number that came this way
create or replace function pg_temp.whole(p_number text, p_origin text) returns text language sql as $f$
  select to_jsonb(i)::text from public.einvoice_inbox i where i.workspace_id = pg_temp.u(102) and i.invoice_number = p_number and i.origin = p_origin
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- the seller (101: owner 1, member 6 who issues invoices and nothing else, admin 4 who does not), the buyer (102: owner 2, admin 3
-- who sees the finances and nothing else), a third business (103: owner 5)
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'linked-' || n || '@deskilo.test', '',
       now(), now(), now() from generate_series(1, 6) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, vat_id, role_permissions, feature_flags,
                               payment_instructions) values
  (pg_temp.u(101), 'Coworkonti', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(1), 'vat_registered', 'DE123456789', '{"admin": [], "member": ["issueInvoices"]}',
   '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true}', '{"iban": "DE89370400440532013000", "bic": "COBADEFFXXX"}'),
  (pg_temp.u(102), 'Atelier Plume', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(2), 'vat_registered', 'DE987654321', '{"admin": ["viewFinances"], "member": []}',
   '{"invoicing": true, "supplyExpenses": true, "purchases": true, "einvoiceCustomerDelivery": true}', '{}'),
  (pg_temp.u(103), 'Elsewhere', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(5), 'not_subject', '', '{}',
   '{"invoicing": true, "supplyExpenses": true, "purchases": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'), (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, true, 'active'),
  (pg_temp.u(202), pg_temp.u(102), pg_temp.u(2), true, true, 'active'), (pg_temp.u(203), pg_temp.u(102), pg_temp.u(3), false, true, 'active'),
  (pg_temp.u(205), pg_temp.u(103), pg_temp.u(5), true, true, 'active');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(206), pg_temp.u(101), pg_temp.u(6), false, false, 'active');
insert into public.members (id, workspace_id, status) values
  (pg_temp.u(301), pg_temp.u(101), 'customer'), (pg_temp.u(302), pg_temp.u(101), 'customer');
insert into public.suppliers (id, workspace_id, supplier_number, name, tax_id_entered, tax_identifier) values
  (pg_temp.u(401), pg_temp.u(102), '1', 'Coworkonti', 'DE 123456789', 'DE123456789'), (pg_temp.u(402), pg_temp.u(102), '2', 'Coworkonti GmbH', '', ''),
  (pg_temp.u(403), pg_temp.u(102), '3', 'Papier Nord', 'DE222222222', 'DE222222222');
insert into public.billing_party_links (id, workspace_id, member_id, target_workspace_id, state, request_id, requested_by, decided_at) values
  (pg_temp.u(501), pg_temp.u(101), pg_temp.u(301), pg_temp.u(102), 'confirmed', pg_temp.u(591), pg_temp.u(201), now());
insert into public.party_links (id, workspace_id, subject_kind, supplier_id, target_workspace_id, state, request_id, requested_by, decided_at) values
  (pg_temp.u(502), pg_temp.u(102), 'supplier', pg_temp.u(401), pg_temp.u(101), 'confirmed', pg_temp.u(592), pg_temp.u(202), now());

do $do$ begin
  perform pg_temp.issue(601, 'F-98', '{222000}', '{20}');
  perform pg_temp.issue(602, 'F-99', '{37000,23040,12000}', '{5.5,20,5.5}');
  perform pg_temp.issue(603, 'F-100', '{9250}', '{5.5}', 301, 601);
  perform pg_temp.issue(604, 'F-101', '{10000}', '{20}', 302);
  perform pg_temp.issue(605, 'F-102', '{10000}', '{20}');
  perform pg_temp.issue(606, 'F-103', '{10000}', '{20}');
  perform pg_temp.issue(607, 'F-104', '{10000}', '{20}');
  perform pg_temp.issue(608, 'F-105', '{10000}', '{20}');
  perform pg_temp.issue(609, 'F-106', '{10000}', '{20}');
  perform pg_temp.issue(610, 'G-1', '{10000}', '{20}', 301, null, 'DE222222222');
  perform pg_temp.issue(611, 'G-2', '{10000}', '{20}', 301, null, 'DE222222222');
  perform pg_temp.issue(n, 'G-' || n - 609, '{10000}', '{20}') from generate_series(612, 620) n where n <> 619;
  perform pg_temp.issue(621, 'G-12', '{10000}', '{20}');
  perform pg_temp.issue(619, 'G-10', '{10000}', '{20}', 301, null, 'DE222222222');
end $do$;

-- who may
select is(pg_temp.deliver(4, 601, 701), 'ERR DKN01', 'an admin without the right to issue delivers nothing');
select is(pg_temp.deliver(2, 601, 701), 'ERR DKN01', 'the buyer does not deliver the seller''s invoice');
select is(pg_temp.deliver(5, 601, 701), 'ERR DKN01', 'nor does a third business');
select is(pg_temp.deliver(1, 601, 701, true), 'ERR DKN01', 'nor an assistant of the seller''s owner');
select is(pg_temp.deliver(1, 699, 701), 'ERR DKN01', 'an unknown invoice gives the same answer');
select is(pg_temp.as_user(1, format('select public.deliver_linked_invoice_v1(%L, null)::text', pg_temp.u(601))), 'ERR DK409', 'a delivery needs a request');
select is((select count(*)::int from public.einvoice_inbox where workspace_id = pg_temp.u(102)), 0, 'nothing was written so far');
select is(pg_temp.deliver(6, 601, 701), '{"state": "delivered"}', 'whoever issues invoices delivers, with that right alone');
select is(pg_temp.deliver(1, 602, 701), 'ERR DK409', 'a request that delivered one invoice does not deliver another');

-- 2,664.00 as issued
select is((select row(e.origin, e.status, e.net_cents, e.tax_cents, e.gross_cents)::text from pg_temp.entry('F-98') e),
          '(linked,received,222000,44400,266400)', '2,664.00 arrives with VAT 444.00');
select is((select row(e.issue_date, e.due_date, e.currency, e.supplier_name, e.document_type)::text from pg_temp.entry('F-98') e),
          '(2026-12-01,2027-01-05,EUR,"Coworkonti GmbH",380)', 'the day is the seller''s, with the due day, currency and seller as issued');
select is((select e.lines from pg_temp.entry('F-98') e),
          '[{"kind": "service", "text": "Position 1", "item_code": "", "quantity": 2, "unit": "h", "unit_price": 1110, "discount": null, "vat_percent": 20, "net_cents": 222000, "tax_cents": 44400, "supply": "service"}]'::jsonb,
          'with its line: text, quantity, unit, net price, rate, net and tax');
select is((select e.pay_to from pg_temp.entry('F-98') e), '{"iban": "DE89370400440532013000", "bic": "COBADEFFXXX"}'::jsonb, 'and the account to pay to');
select is((select e.supplier_id from pg_temp.entry('F-98') e), pg_temp.u(401), 'the supplier is the linked one, not the one with the same name');
select is((select count(*)::int from public.supplier_review_candidates where workspace_id = pg_temp.u(102)), 0, 'and nobody has to look for it');
select is((select row(e.source_xml, e.syntax, e.document_hash)::text from pg_temp.entry('F-98') e), '(,,)', 'there is no file');
select is(pg_temp.as_user(2, format('select public.einvoice_inbox_file_v1(%L)::text', (select id from pg_temp.entry('F-98')))), 'ERR DKN01', 'and none is handed out');
select is(pg_temp.as_user(2, format('select count(*)::text from public.einvoice_originals_v1(%L)', pg_temp.u(102))), '0', 'nor listed among the originals');
select is(pg_temp.as_user(3, format('select count(*)::text from public.einvoice_inbox where workspace_id = %L', pg_temp.u(102))), '1', 'the buyer''s finance reader sees it');

-- what each side can read of the other
select is(pg_temp.as_user(1, 'select count(*)::text from public.einvoice_inbox'), '0', 'the seller reads no entry of the buyer');
select is(pg_temp.as_user(1, format('select public.einvoice_inbox_file_v1(%L)::text', (select id from pg_temp.entry('F-98')))), 'ERR DKN01', 'by function neither');
select is(pg_temp.as_user(2, format('select count(*)::text from public.invoices where id = %L', pg_temp.u(601))), '0', 'the buyer does not read the seller''s invoice by the entry');
select is(pg_temp.as_user(5, 'select count(*)::text from public.einvoice_inbox'), '0', 'a third business reads nothing');
select is(pg_temp.as_user(1, 'select count(*)::text from public.invoice_link_deliveries'), 'ERR 42501', 'the table of deliveries is read by its function only');

-- again, and whatever the buyer did
select is(pg_temp.deliver(1, 601, 702), '{"state": "delivered"}', 'sent twice is delivered');
select is((select count(*)::int from public.einvoice_inbox where workspace_id = pg_temp.u(102)), 1, 'and one entry');
select is(pg_temp.as_user(2, format('select public.reject_einvoice(%L, ''not ours'')::text', (select id from pg_temp.entry('F-98')))), '', 'the buyer rejects it');
select is(pg_temp.deliver(1, 601, 703), '{"state": "delivered"}', 'and the seller hears the same');
select is(pg_temp.as_user(6, format('select string_agg(invoice_id::text, '','') from public.invoice_link_deliveries_v1(%L)', pg_temp.u(101))),
          pg_temp.u(601)::text, 'the seller sees which invoice was delivered');
select is(pg_temp.as_user(4, format('select count(*)::text from public.invoice_link_deliveries_v1(%L)', pg_temp.u(101))), 'ERR DKN01', 'not without the right');

-- two rates, a credit note
select is(pg_temp.deliver(1, 602, 704), '{"state": "delivered"}', 'an invoice of two rates is delivered');
select is((select string_agg(l ->> 'tax_cents', ' ' order by n) || ' of ' || (pg_temp.entry('F-99')).tax_cents || ' in ' || (pg_temp.entry('F-99')).gross_cents
             from jsonb_array_elements((pg_temp.entry('F-99')).lines) with ordinality z(l, n)), '2035 4608 660 of 7303 in 79343', '793.43: each line with its own tax');
select is((pg_temp.entry('F-99')).lines -> 1 ->> 'supply', 'goods', 'a line of goods says so');
select is(pg_temp.deliver(1, 603, 705), '{"state": "delivered"}', 'the credit note of 97.59 is delivered');
select is((select row(e.document_type, e.gross_cents, e.credited_number, e.credited_invoice_id = b.source_invoice_id)::text
             from pg_temp.entry('F-100') e, pg_temp.entry('F-98') b), '(381,9759,F-98,t)', 'and names the bill it lowers, which is here');

-- where nothing arrives
select is(pg_temp.deliver(1, 604, 706), '{"state": "not_delivered", "reason": "no_link"}'::jsonb::text, 'a customer without a link');
do $do$ begin update public.workspaces set feature_flags = feature_flags || '{"purchases": false}' where id = pg_temp.u(102); end $do$;
select is(pg_temp.deliver(1, 605, 707), '{"state": "not_delivered", "reason": "no_purchases"}'::jsonb::text, 'a buyer without purchases');
do $do$ begin
  update public.workspaces set feature_flags = feature_flags || '{"purchases": true}', environment = 'prod' where id = pg_temp.u(102);
  update public.workspaces set environment = 'dev' where id = pg_temp.u(101);
end $do$;
select is(pg_temp.deliver(1, 605, 707), '{"state": "not_delivered", "reason": "copy"}'::jsonb::text, 'a copy of a business delivers nothing to a live one');
do $do$ begin update public.workspaces set environment = 'prod' where id = pg_temp.u(101); end $do$;
select is(pg_temp.as_user(2, format('select public.revoke_party_link_v1(%L) ->> ''state''', pg_temp.u(502))), 'revoked', 'the buyer ends its link');
select is(pg_temp.deliver(1, 605, 707), '{"state": "not_delivered", "reason": "no_link"}'::jsonb::text, 'and nothing arrives any more');
do $do$ begin update public.party_links set state = 'confirmed', revoked_at = null, revoked_by = null where id = pg_temp.u(502); end $do$;
select is((select count(*)::int from public.einvoice_inbox where workspace_id = pg_temp.u(102)), 3, 'none of these wrote anything');

-- the same invoice as a file
select isnt(pg_temp.upload('F-102', 10000, 2000), null, 'the file comes first');
select is(pg_temp.deliver(1, 605, 708), '{"state": "delivered"}', 'then the delivery');
select is((select row(count(*), min(origin), count(source_xml), count(source_invoice_id), count(lines), sum(cardinality(check_reasons)))::text
             from public.einvoice_inbox where workspace_id = pg_temp.u(102) and invoice_number = 'F-102'), '(1,file,1,1,1,0)', 'one entry with two origins, the file kept');
select is(pg_temp.deliver(1, 606, 709) || (pg_temp.upload('F-103', 10000, 2000) = (pg_temp.entry('F-103')).id::text),
          '{"state": "delivered"}true', 'the other way round the file joins the entry');
select is((select row(count(*), min(origin), count(source_xml), count(source_invoice_id), count(lines), sum(cardinality(check_reasons)))::text
             from public.einvoice_inbox where workspace_id = pg_temp.u(102) and invoice_number = 'F-103'), '(1,linked,1,1,1,0)', 'one entry again');
select is(pg_temp.deliver(1, 607, 710) || (pg_temp.upload('F-104', 10001, 2000) is not null) || pg_temp.upload('F-105', 9999, 2000) is not null
          and pg_temp.deliver(1, 608, 711) is not null, true, 'the same number with another content, in both orders');
select is((select string_agg(invoice_number || ' ' || origin || ' ' || coalesce(nullif(array_to_string(check_reasons, ','), ''), '-'), ', ' order by (invoice_number || origin) collate "C")
             from public.einvoice_inbox where workspace_id = pg_temp.u(102) and invoice_number in ('F-104', 'F-105')),
          'F-104 file same_number, F-104 linked -, F-105 file -, F-105 linked same_number', 'both stay, the later one is to be checked');

-- the supplier of a linked invoice is the one the link names
do $do$ begin perform set_config('t.a', pg_temp.upload('G-1', 10000, 2000, 'DE222222222'), false), set_config('t.b', pg_temp.whole('G-1', 'file'), false); end $do$;
select is(pg_temp.deliver(1, 610, 720), '{"state": "delivered"}', 'an invoice that states the number of another supplier of the buyer');
select is(pg_temp.entries('G-1'), 'file 403 {} | linked 401 {same_number,tax_number}', 'is an entry of its own, of the linked supplier, to be checked');
select is(pg_temp.whole('G-1', 'file'), current_setting('t.b'), 'and the other supplier''s entry is unchanged in every column');
select is(pg_temp.deliver(1, 611, 721) || pg_temp.entries('G-2'), '{"state": "delivered"}linked 401 {tax_number}', 'delivered first it is to be checked too');
select is(public.einvoice_aside_reason(pg_temp.u(102), '{"number": "G-2", "supplier_vat_id": "DE222222222", "buyer_vat_id": "DE987654321"}'), null,
          'and does not set the other supplier''s document aside');
do $do$ begin perform set_config('t.b', pg_temp.whole('G-2', 'linked'), false), set_config('t.a', pg_temp.upload('G-2', 10000, 2000, 'DE222222222'), false); end $do$;
select is(pg_temp.entries('G-2'), 'file 403 {same_number} | linked 401 {tax_number}', 'the other supplier''s file is an entry of its own');
select is(pg_temp.whole('G-2', 'linked'), current_setting('t.b'), 'and the delivered one is unchanged');

-- a decided entry stays as it is; an open one keeps its file as the evidence
do $do$ begin
  perform pg_temp.upload('G-3', 10000, 2000);
  perform pg_temp.as_user(2, format('select public.reject_einvoice(%L, ''twice'')::text', (select id from pg_temp.entry('G-3'))));
  perform set_config('t.b', pg_temp.whole('G-3', 'file'), false);
end $do$;
select is(pg_temp.deliver(1, 612, 722), '{"state": "delivered"}', 'the invoice of an entry that is decided is delivered');
select is(pg_temp.whole('G-3', 'file'), current_setting('t.b'), 'and changes nothing of it');
select is(pg_temp.entries('G-3'), 'file 401 {} | linked 401 {same_number}', 'a rejected file: the invoice is an entry of its own, to be checked');
do $do$ begin
  perform pg_temp.upload('G-8', 10000, 2000, 'DE123456789', 'DE02 1203 0000 0000 2020 51'), pg_temp.upload('G-9', 10000, 2000), pg_temp.upload('G-10', 10000, 2000);
end $do$;
select is(pg_temp.match('G-8', 801) || pg_temp.match('G-9', 802) || pg_temp.match('G-10', 803), '', 'three files are matched');
do $do$ begin perform set_config('t.b', pg_temp.whole('G-8', 'file') || pg_temp.whole('G-9', 'file') || pg_temp.whole('G-10', 'file'), false); end $do$;
select is(pg_temp.deliver(1, 617, 727) || pg_temp.deliver(1, 618, 728) || pg_temp.deliver(1, 619, 729),
          repeat('{"state": "delivered"}', 3), 'the seller hears the same of all three');
select is(pg_temp.whole('G-8', 'file') || pg_temp.whole('G-9', 'file') || pg_temp.whole('G-10', 'file'), current_setting('t.b'), 'none of them changes');
select is(pg_temp.entries('G-8'), 'file 401 {} | linked 401 {same_number,pay_to}', 'matched with another account: an entry of its own, to be checked');
select is(pg_temp.entries('G-9'), 'file 401 {}', 'matched and agreeing: no new entry');
select is(pg_temp.entries('G-10'), 'file 401 {} | linked 401 {same_number,tax_number}', 'matched with another tax number: an entry of its own, to be checked');
do $do$ begin perform pg_temp.upload('G-4', 10000, 2000, 'DE123456789', 'DE02 1203 0000 0000 2020 51'), pg_temp.deliver(1, 613, 723); end $do$;
select is((select row(e.pay_to, e.check_reasons, e.source_invoice_id is not null)::text from pg_temp.entry('G-4') e), '(,{pay_to},t)',
          'another account than in the file is a mark, and the file stays the evidence');
do $do$ begin perform pg_temp.deliver(1, 614, 724), pg_temp.upload('G-5', 10000, 2000, 'DE123456789', 'DE02 1203 0000 0000 2020 51'); end $do$;
select is((select row(e.pay_to ->> 'iban', e.check_reasons, e.source_xml is not null)::text from pg_temp.entry('G-5') e), '(DE89370400440532013000,{pay_to},t)',
          'in the other order too');

do $do$ begin
  perform pg_temp.as_user(2, format('select public.ingest_einvoice(%L, ''ubl'', %L, %L)::text', pg_temp.u(102),
    pg_temp.file('formerly DE89370400440532013000', 'DE02 1203 0000 0000 2020 51'),
    '{"number": "G-11", "issue_date": "2026-12-01", "currency": "EUR", "supplier_name": "C", "supplier_vat_id": "DE123456789", "net_cents": 10000, "tax_cents": 2000, "gross_cents": 12000}'));
  perform pg_temp.deliver(1, 620, 730);
end $do$;
select is(pg_temp.entries('G-11'), 'file 401 {pay_to}', 'the account in a note of the file is not the account to pay to');
select is(array[public.einvoice_file_agrees_on_account(pg_temp.file('a', ''), '{}'), public.einvoice_file_agrees_on_account(pg_temp.file('a', ''), '{"iban": "DE1"}'),
                public.einvoice_file_agrees_on_account(pg_temp.file('a', 'de 1'), '{"iban": "DE1", "qr_iban": "DE2"}'),
                public.einvoice_file_agrees_on_account(pg_temp.file('a', 'DE1'), '{}'), public.einvoice_file_agrees_on_account('no xml', '{}'),
                public.einvoice_file_agrees_on_account('<r:I xmlns:r="urn:r"><r:PayeePartyCreditorFinancialAccount><r:IBANID>DE1</r:IBANID></r:PayeePartyCreditorFinancialAccount><r:PayeePartyCreditorFinancialAccount><r:ProprietaryID>77</r:ProprietaryID></r:PayeePartyCreditorFinancialAccount></r:I>', '{"iban": "DE1"}')],
          array[true, false, true, false, false, false], 'the accounts agree when neither names one, or the invoice has every one the file names');

do $do$ begin
  perform pg_temp.deliver(1, 621, 731), pg_temp.as_user(2, format('select public.reject_einvoice(%L, ''twice'')::text', (select id from pg_temp.entry('G-12'))));
  perform set_config('t.b', pg_temp.whole('G-12', 'linked'), false), set_config('t.a', pg_temp.upload('G-12', 10000, 2000), false);
end $do$;
select is(pg_temp.entries('G-12') || pg_temp.whole('G-12', 'linked'), 'file 401 {same_number} | linked 401 {}' || current_setting('t.b'),
          'a rejected delivery stays as it is, and the file is an entry of its own');

-- a supplier record without a tax identifier proves nothing
do $do$ begin
  update public.suppliers set tax_id_entered = '', tax_identifier = '' where id = pg_temp.u(401);
  perform pg_temp.upload('G-6', 10000, 2000), pg_temp.deliver(1, 615, 725);
  perform pg_temp.deliver(1, 616, 726), pg_temp.upload('G-7', 10000, 2000);
end $do$;
select is((select string_agg(origin || ' ' || (supplier_id = pg_temp.u(401)) || ' ' || array_to_string(check_reasons, ','), ' | ' order by (invoice_number || origin) collate "C")
             from public.einvoice_inbox where workspace_id = pg_temp.u(102) and invoice_number in ('G-6', 'G-7')),
          'file false  | linked true same_number | file false same_number | linked true ', 'two entries in either order, the later one to be checked');

-- the seller ends the link, a business goes
select is(pg_temp.as_user(1, format('select public.revoke_billing_party_link_v1(%L) ->> ''state''', pg_temp.u(501))), 'revoked', 'the seller ends its link');
select is(pg_temp.deliver(1, 609, 712), '{"state": "not_delivered", "reason": "no_link"}'::jsonb::text, 'and nothing arrives either');
select is((select count(*)::int from pg_constraint c where c.contype = 'f' and c.conrelid = 'public.einvoice_inbox'::regclass
             and c.confrelid in ('public.invoices'::regclass, 'public.party_links'::regclass, 'public.billing_party_links'::regclass)),
          0, 'an entry is bound to no row of the seller');

select * from finish();
rollback;
