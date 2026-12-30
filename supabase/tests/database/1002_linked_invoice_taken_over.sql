-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What the buyer reads of an entry of its inbox, and what becomes of it: one reader with the supplier, the order, the credited
-- bill and whether the account to pay to is known; taking it over into one draft, matching, rejecting, what waits for whom, and the deletion of either
-- business. Rolled back.
begin;
select plan(138);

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
-- a file with this note, and this account to pay to in its own element ('' for none), as number/bank with its bank
create or replace function pg_temp.file(p_note text, p_iban text) returns text language sql as $f$
  select '<?xml version="1.0" encoding="UTF-8"?><Invoice xmlns="urn:oasis:names:specification:ubl:schema:xsd:Invoice-2"'
    || ' xmlns:cac="urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2"'
    || ' xmlns:cbc="urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2"><cbc:Note>' || p_note || '</cbc:Note>'
    || case when p_iban = '' then '' else '<cac:PaymentMeans><cac:PayeeFinancialAccount><cbc:ID>' || split_part(p_iban, '/', 1) || '</cbc:ID>'
         || case when p_iban like '%/%' then '<cac:FinancialInstitutionBranch><cbc:ID>' || split_part(p_iban, '/', 2) || '</cbc:ID></cac:FinancialInstitutionBranch>' else '' end
         || '</cac:PayeeFinancialAccount></cac:PaymentMeans>' end || '</Invoice>'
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
  p_iban text default 'DE89 3704 0044 0532 0130 00', p_day date default '2026-12-01') returns text language sql as $f$
  select pg_temp.as_user(2, format('select public.ingest_einvoice(%L, ''ubl'', %L, %L)::text', pg_temp.u(102), pg_temp.file(p_number || p_net, p_iban),
    jsonb_build_object('number', p_number, 'issue_date', p_day, 'currency', 'EUR', 'supplier_name', 'Coworkonti GmbH',
      'supplier_vat_id', p_vat, 'net_cents', p_net, 'tax_cents', p_tax, 'gross_cents', p_net + p_tax)))
$f$;
-- an issued invoice of business 101 to member p_member, of one line per pair of net and rate
create or replace function pg_temp.issue(p_id int, p_number text, p_nets int[], p_pcts numeric[], p_member int default 301, p_credits int default null,
  p_vat text default 'DE123456789', p_day date default '2026-12-01', p_order text default '')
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
          'full', (p_day + time '23:30') at time zone 'Europe/Berlin', p_day + 35, v_totals,
          jsonb_build_object('seller', jsonb_build_object('name', 'Coworkonti GmbH', 'vat_id', p_vat, 'country', 'DE'),
            'buyer', jsonb_build_object('order', p_order, 'reference', '')), 'standalone', p_day, case when p_credits is not null then pg_temp.u(p_credits) end);
end $f$;
-- what user n reads of the entry with that number, or ERR and the code
create or replace function pg_temp.read(p_number text, n int default 3) returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.einvoice_inbox_entry_v1(%L)::text', (select id from pg_temp.entry(p_number))))
$f$;
-- one field of it, as the finance reader reads it
create or replace function pg_temp.said(p_number text, p_field text) returns text language sql as $f$
  select case when r like 'ERR%' then r else coalesce(r::jsonb #>> string_to_array(p_field, '.'), 'null') end from pg_temp.read(p_number) r
$f$;
-- the seller asks to be paid to this account from now on ('' for none)
create or replace function pg_temp.account(p_iban text) returns void language sql as $f$
  update public.workspaces set payment_instructions = case when p_iban = '' then '{}'::jsonb else jsonb_build_object('iban', p_iban) end where id = pg_temp.u(101)
$f$;
create or replace function pg_temp.pay(p_block jsonb) returns void language sql as $f$
  update public.workspaces set payment_instructions = p_block where id = pg_temp.u(101)
$f$;
-- an invoice of 120.00 is issued and delivered
create or replace function pg_temp.arrives(p_id int, p_number text, p_day date default '2026-12-01', p_order text default '') returns void language plpgsql as $f$
begin
  perform pg_temp.issue(p_id, p_number, '{10000}', '{20}', 301, null, 'DE123456789', p_day, p_order);
  if pg_temp.deliver(1, p_id, p_id + 1000) <> '{"state": "delivered"}' then raise exception 'not delivered: %', p_number; end if;
end $f$;
-- member 7 records a bill of 120.00 with this reference at a supplier; its id
create or replace function pg_temp.bill(p_reference text, p_supplier int default 401) returns text language sql as $f$
  select pg_temp.as_user(7, format('select public.save_purchase_draft_v1(%L, gen_random_uuid(), 0, %L) ->> ''purchase_id''', pg_temp.u(102), jsonb_build_object(
    'kind', 'bill', 'supplier_id', pg_temp.u(p_supplier), 'original_reference', p_reference, 'original_date', '2026-12-01', 'lines',
    '[{"gross_cents": 12000, "net_cents": 10000, "tax_cents": 2000, "tax_rate_percent": 20, "recoverable_tax_cents": 2000, "recognition_kind": "operating"}]'::jsonb)))
$f$;
-- member 7, or user n, links the entry of that number to a purchase
create or replace function pg_temp.linked(p_number text, p_bill text, n int default 7) returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.link_purchase_source_v1(%L, %L, ''inbox'', %L, 1, gen_random_uuid()) ->> ''purchase_id''',
    pg_temp.u(102), p_bill, (select id from pg_temp.entry(p_number))))
$f$;
-- member 7 sends a bill to approval and the owner decides it
create or replace function pg_temp.decided(p_bill text, p_yes boolean, p_between text default '') returns text language sql as $f$
  select pg_temp.as_user(7, format('select public.submit_purchase_v1(%L, %L, 1, gen_random_uuid()) ->> ''state''', pg_temp.u(102), p_bill)) || ' '
      || case when p_between = '' then '' else left(pg_temp.linked(p_between, p_bill), 0) end
      || pg_temp.as_user(2, format('select public.decide_purchase_v1(%L, %L, 1, %L, ''said'', gen_random_uuid()) ->> ''state''', pg_temp.u(102), p_bill, p_yes))
$f$;
-- the link of that entry as one made before links were marked, to a purchase decided at these times
create or replace function pg_temp.unmarked(p_number text, p_decided timestamptz, p_legacy timestamptz default null) returns void language plpgsql as $f$
declare v uuid := (pg_temp.of(p_number)).id; begin
  update public.purchase_sources set linked_after_draft = null where purchase_id = v;
  alter table public.purchase_documents disable trigger user;
  update public.purchase_documents set decided_at = p_decided, legacy_decided_at = p_legacy where id = v;
  alter table public.purchase_documents enable trigger user;
end $f$;
-- user n takes the entry of that number over: 'created' or 'there' and the purchase, or ERR and the code
create or replace function pg_temp.take(n int, p_number text, p_req int, p_more jsonb default '{}', p_client boolean default false) returns text language sql as $f$
  select case when r like 'ERR%' then r else (case when (r::jsonb ->> 'created')::boolean then 'created ' else 'there ' end) || (r::jsonb ->> 'purchase_id') end
    from pg_temp.as_user(n, format('select public.take_over_einvoice_v1(%L, %L, %L, %s)::text', pg_temp.u(102), (select id from pg_temp.entry(p_number)),
      jsonb_build_object('original_reference', p_number, 'original_date', '2026-12-01', 'lines',
        '[{"gross_cents": 12000, "net_cents": 10000, "tax_cents": 2000, "tax_rate_percent": 20, "recoverable_tax_cents": 2000, "recognition_kind": "operating"}]'::jsonb) || p_more,
      case when p_req is null then 'null' else quote_literal(pg_temp.u(p_req)) end), p_client) r
$f$;
-- the purchase the entry of that number is in
create or replace function pg_temp.of(p_number text) returns public.purchase_documents language sql as $f$
  select d.* from public.purchase_sources s join public.purchase_documents d on d.id = s.purchase_id
   where s.source_kind = 'inbox' and s.source_id = (select id from pg_temp.entry(p_number))
$f$;
-- how many received invoices my_waiting_v1 says wait for user n in business 102, or 'absent'
create or replace function pg_temp.waiting(n int) returns text language sql as $f$
  select coalesce((select e #>> '{invoices,count}' from jsonb_array_elements(pg_temp.as_user(n, 'select public.my_waiting_v1()::text')::jsonb) e
                    where e ->> 'workspace_id' = pg_temp.u(102)::text), 'absent')
$f$;
create or replace function pg_temp.flags(p_flags jsonb) returns void language sql as $f$
  update public.workspaces set feature_flags = feature_flags || p_flags where id = pg_temp.u(102)
$f$;
-- everything a business has of what came to it or was delivered by it
create or replace function pg_temp.holds(p_ws int) returns text language sql as $f$
  select md5(string_agg(x.r, '|' order by x.r collate "C")) || ' ' || count(*) from (
    select to_jsonb(t)::text from public.einvoice_inbox t where workspace_id = pg_temp.u(p_ws)
    union all select to_jsonb(t)::text from public.purchase_documents t where workspace_id = pg_temp.u(p_ws)
    union all select to_jsonb(t)::text from public.purchase_lines t where workspace_id = pg_temp.u(p_ws)
    union all select to_jsonb(t)::text from public.purchase_sources t where workspace_id = pg_temp.u(p_ws)
    union all select to_jsonb(t)::text from public.purchase_obligations t where workspace_id = pg_temp.u(p_ws)
    union all select to_jsonb(t)::text from public.suppliers t where workspace_id = pg_temp.u(p_ws)
    union all select to_jsonb(t)::text from public.invoices t where workspace_id = pg_temp.u(p_ws)
    union all select to_jsonb(t)::text from public.invoice_link_deliveries t where workspace_id = pg_temp.u(p_ws)) x(r)
$f$;
-- what a statement answers once business p_ws is deleted, its purchases first, which its suppliers and
-- members would otherwise wait for; it is undone again
create or replace function pg_temp.without(p_ws int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  delete from public.purchase_obligations where workspace_id = pg_temp.u(p_ws);
  delete from public.purchase_documents where workspace_id = pg_temp.u(p_ws);
  delete from public.workspaces where id = pg_temp.u(p_ws);
  execute p_sql into v;
  raise exception using errcode = 'XX001', message = coalesce(v, 'null');
exception when others then
  return case when sqlstate = 'XX001' then sqlerrm else 'ERR ' || sqlstate || ' ' || sqlerrm end;
end $f$;
grant execute on all functions in schema pg_temp to authenticated;

-- the seller (101: owner 1, member 6 who issues invoices and nothing else, admin 4 who does not), the buyer (102: owner 2, admin 3
-- who sees the finances and nothing else, member 7 who records bills and nothing else), a third business (103: owner 5)
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'linked-' || n || '@deskilo.test', '',
       now(), now(), now() from generate_series(1, 7) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, vat_id, role_permissions, feature_flags,
                               payment_instructions) values
  (pg_temp.u(101), 'Coworkonti', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(1), 'vat_registered', 'DE123456789', '{"admin": [], "member": ["issueInvoices"]}',
   '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true}', '{"iban": "DE89370400440532013000", "bic": "COBADEFFXXX"}'),
  (pg_temp.u(102), 'Atelier Plume', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(2), 'vat_registered', 'DE987654321', '{"admin": ["viewFinances"], "member": ["managePurchases"]}',
   '{"invoicing": true, "supplyExpenses": true, "purchases": true, "einvoiceCustomerDelivery": true}', '{}'),
  (pg_temp.u(103), 'Elsewhere', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(5), 'not_subject', '', '{}',
   '{"invoicing": true, "supplyExpenses": true, "purchases": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'), (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, true, 'active'),
  (pg_temp.u(202), pg_temp.u(102), pg_temp.u(2), true, true, 'active'), (pg_temp.u(203), pg_temp.u(102), pg_temp.u(3), false, true, 'active'),
  (pg_temp.u(205), pg_temp.u(103), pg_temp.u(5), true, true, 'active');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(206), pg_temp.u(101), pg_temp.u(6), false, false, 'active'), (pg_temp.u(207), pg_temp.u(102), pg_temp.u(7), false, false, 'active');
insert into public.members (id, workspace_id, status) values
  (pg_temp.u(301), pg_temp.u(101), 'customer'), (pg_temp.u(302), pg_temp.u(101), 'customer');
insert into public.suppliers (id, workspace_id, supplier_number, name, tax_id_entered, tax_identifier) values
  (pg_temp.u(401), pg_temp.u(102), '1', 'Coworkonti', 'DE 123456789', 'DE123456789'), (pg_temp.u(402), pg_temp.u(102), '2', 'Coworkonti GmbH', '', ''),
  (pg_temp.u(403), pg_temp.u(102), '3', 'Papier Nord', 'DE222222222', 'DE222222222');
insert into public.billing_party_links (id, workspace_id, member_id, target_workspace_id, state, request_id, requested_by, decided_at) values
  (pg_temp.u(501), pg_temp.u(101), pg_temp.u(301), pg_temp.u(102), 'confirmed', pg_temp.u(591), pg_temp.u(201), now());
insert into public.party_links (id, workspace_id, subject_kind, supplier_id, target_workspace_id, state, request_id, requested_by, decided_at) values
  (pg_temp.u(502), pg_temp.u(102), 'supplier', pg_temp.u(401), pg_temp.u(101), 'confirmed', pg_temp.u(592), pg_temp.u(202), now());


-- ── one reader for the bill to take over ────────────────────────────────────────────────────────────────
do $do$ begin perform pg_temp.issue(601, 'F-98', '{222000}', '{20}'), pg_temp.deliver(1, 601, 1601); perform pg_temp.issue(603, 'F-100', '{9250}', '{5.5}', 301, 601), pg_temp.deliver(1, 603, 1603); end $do$;
select is(pg_temp.said('F-98', 'origin') || ' ' || pg_temp.said('F-98', 'has_file') || ' ' || pg_temp.said('F-98', 'status') || ' ' || pg_temp.said('F-98', 'gross_cents'),
          'linked false received 266400', 'whoever sees the finances reads the entry: how it came, that it has no file, its state and total');
select is(pg_temp.said('F-98', 'lines')::jsonb, (pg_temp.entry('F-98')).lines, 'with its lines as issued');
select is(pg_temp.said('F-98', 'check_reasons'), '[]', 'and nothing to look at');
select is(pg_temp.said('F-98', 'supplier.id'), pg_temp.u(401)::text, 'the supplier is the one the link names, not the one of the same name');
select is(pg_temp.read('F-98') ~ '(link_id|source_invoice_id|credited_invoice_id)' or pg_temp.read('F-98') like '%' || pg_temp.u(601) || '%', false, 'no row of the seller is named');
select is(pg_temp.read('F-98', 7), 'ERR DKN01', 'the right to record bills alone does not read it');
select is(pg_temp.read('F-98', 5), 'ERR DKN01', 'another business gets the answer of an unknown entry');
select is(pg_temp.read('F-98', 1), 'ERR DKN01', 'the seller too');
select is(pg_temp.read('no such number', 2), 'ERR DKN01', 'which an unknown one gives');
select is(pg_temp.as_user(2, format('select public.einvoice_inbox_entry_v1(%L)::text', (select id from pg_temp.entry('F-98'))), true), 'ERR DKN01', 'an assistant reads none');
select is(has_function_privilege('anon', 'public.einvoice_inbox_entry_v1(uuid)', 'execute'), false, 'nor does somebody who is not signed in');
select is(pg_temp.as_user(3, format('select string_agg(origin || cardinality(check_reasons), '','' order by invoice_number collate "C") from public.einvoice_inbox where workspace_id = %L', pg_temp.u(102))),
          'linked0,linked0', 'the list itself says how an entry came and what is to be checked');
-- the order the invoice names
insert into public.purchase_orders (id, workspace_id, year, number, supplier_id, state, currency, created_by_member_id, sent_at, sent_via, document_number)
select pg_temp.u(id), pg_temp.u(102), 2026, no, pg_temp.u(sup), st, 'EUR', pg_temp.u(202), case when st = 'draft' then null else now() end,
       case when st = 'draft' then null else 'print' end, doc
  from (values (651, 7, 401, 'sent', null), (652, 8, 401, 'sent', 'BC-0008'), (653, 9, 403, 'sent', null), (654, 10, 401, 'draft', null)) o(id, no, sup, st, doc);
do $do$ begin
  perform pg_temp.arrives(621, 'O-1', p_order => 'Order 2026-0007 of 1 Dec'), pg_temp.arrives(622, 'O-2', p_order => 'bc-0008'), pg_temp.arrives(623, 'O-3', p_order => '2026-0007, BC-0008'),
    pg_temp.arrives(624, 'O-4', p_order => '2026-0009'), pg_temp.arrives(625, 'O-5', p_order => '2026-00071'), pg_temp.arrives(626, 'O-6', p_order => '2026-0010');
end $do$;
select is(pg_temp.said('O-1', 'order.id') || ' ' || pg_temp.said('O-1', 'order.number'), pg_temp.u(651) || ' 2026-0007', 'the order whose number the reference names');
select is(pg_temp.said('O-2', 'order.id') || ' ' || pg_temp.said('O-2', 'order.number'), pg_temp.u(652) || ' BC-0008', 'by the number it was sent with, in any case');
select is(pg_temp.said('O-3', 'order'), 'null', 'none when it names two');
select is(pg_temp.said('O-4', 'order'), 'null', 'none when the order is another supplier''s');
select is(pg_temp.said('O-5', 'order'), 'null', 'none when the number is part of a longer one');
select is(pg_temp.said('O-6', 'order'), 'null', 'none that was never sent');
select is(pg_temp.said('F-98', 'order'), 'null', 'none without a reference');
-- the bill a credit note lowers
select is(pg_temp.said('F-100', 'credited_number') || ' ' || pg_temp.said('F-100', 'credited_purchase'), 'F-98 null', 'a credit note names its bill; as long as that is no purchase there is none');
select is(pg_temp.bill('F-98', 403) ~ '^[0-9a-f-]{36}$', true, 'another supplier has a bill of that number');
select is(pg_temp.said('F-100', 'credited_purchase'), 'null', 'which is not the one');
do $do$ begin perform set_config('t.typed', pg_temp.bill('f-98 '), false); end $do$;
select is(pg_temp.said('F-100', 'credited_purchase.id'), current_setting('t.typed'), 'a bill typed by hand with that number, of the same supplier, is');
do $do$ begin perform set_config('t.twice', pg_temp.bill('F- 98'), false); end $do$;
select is(pg_temp.said('F-100', 'credited_purchase'), 'null', 'none when two fit');
select is(pg_temp.linked('F-98', current_setting('t.twice')), current_setting('t.twice'), 'the entry of the bill becomes one of the two');
select is(pg_temp.said('F-100', 'credited_purchase.id'), current_setting('t.twice'), 'and that is the one, whatever else has the number');
select is(pg_temp.said('F-98', 'purchase.id') || ' ' || pg_temp.said('F-98', 'purchase.state'), current_setting('t.twice') || ' draft', 'an entry says which purchase it is in');
select is(pg_temp.decided(current_setting('t.twice'), false), 'pending rejected', 'the owner rejects that bill');
select is(pg_temp.said('F-100', 'credited_purchase.id'), current_setting('t.typed'), 'and the other one is left');
-- the account to pay to
do $do$ begin perform set_config('t.supplier', (select to_jsonb(s)::text from public.suppliers s where s.id = pg_temp.u(401)), false); end $do$;
select is(pg_temp.said('F-98', 'account'), 'first', 'the first bill of a supplier with an account');
do $do$ begin
  perform pg_temp.account(''), pg_temp.arrives(631, 'N-1', '2026-12-04');
  perform pg_temp.account('DE89370400440532013000'), pg_temp.arrives(632, 'A-1'), pg_temp.arrives(633, 'A-2');
  perform pg_temp.account('DE02120300000000202051'), pg_temp.arrives(634, 'A-3', '2026-12-02'), pg_temp.arrives(635, 'A-4', '2026-12-03'), pg_temp.arrives(636, 'A-5', '2026-12-05');
end $do$;
select is(pg_temp.said('N-1', 'account'), 'none', 'an invoice that names no account');
select is(pg_temp.said('A-2', 'account'), 'first', 'an earlier bill nobody decided is no measure');
select is(pg_temp.match('A-1', 801), '', 'the first is matched');
select is(pg_temp.said('A-2', 'account'), 'same', 'the same account as on the last decided bill');
select is(pg_temp.said('A-3', 'account'), 'changed', 'another account than on it');
select is(pg_temp.as_user(2, format('select public.reject_einvoice(%L, ''no'')::text', (select id from pg_temp.entry('A-3')))), '', 'that one is rejected');
select is(pg_temp.said('A-4', 'account') || ' ' || pg_temp.said('A-2', 'account'), 'changed same', 'a rejected bill is never the measure');
select is(pg_temp.match('A-4', 802), '', 'one with the new account is matched');
select is(pg_temp.said('A-2', 'account') || ' ' || pg_temp.said('A-5', 'account'), 'changed same', 'from then on that one is the measure, not any earlier one');
select is(pg_temp.match('N-1', 803), '', 'a later bill without an account is matched');
select is(pg_temp.said('A-5', 'account'), 'same', 'and is passed over');
do $do$ begin perform pg_temp.upload('U-1', 100, 20, p_iban => 'DE02 1203 0000 0000 2020 51'), pg_temp.upload('U-2', 100, 20), pg_temp.upload('U-3', 100, 20, p_iban => ''); end $do$;
select is(pg_temp.said('U-1', 'has_file') || ' ' || pg_temp.said('U-1', 'account') || ' ' || pg_temp.said('U-2', 'account') || ' ' || pg_temp.said('U-3', 'account'), 'true same changed none', 'of a file its own elements are read');
do $do$ begin perform pg_temp.account('DE89370400440532013000'), pg_temp.arrives(637, 'A-6', '2026-12-06'); perform pg_temp.upload('A-6', 10000, 2000, p_iban => 'DE02 1203 0000 0000 2020 51', p_day => '2026-12-06'); end $do$;
select is(pg_temp.said('A-6', 'check_reasons') || ' ' || pg_temp.said('A-6', 'account'), '["pay_to"] changed', 'where the file and the invoice disagree it is never the same');
do $do$ begin perform pg_temp.arrives(638, 'A-7', '2026-12-03'); end $do$;
select is(pg_temp.match('A-7', 804), '', 'a second bill of the last day, with the other account, is matched');
select is(pg_temp.said('A-5', 'account') || ' ' || pg_temp.said('A-2', 'account'), 'changed changed', 'two accounts on the last day: neither is the same');
select is((select to_jsonb(s)::text from public.suppliers s where s.id = pg_temp.u(401)), current_setting('t.supplier'), 'the record of the supplier is as it was');
do $do$ begin perform pg_temp.upload('V-1', 10000, 2000, 'DE222222222'), pg_temp.upload('V-2', 10000, 2000, 'DE222222222'); perform set_config('t.v', pg_temp.bill('V-1', 403), false), pg_temp.linked('V-1', current_setting('t.v')); end $do$;
select is(pg_temp.said('V-2', 'account'), 'first', 'a file in a draft is not decided');
select is(pg_temp.decided(current_setting('t.v'), true) || ' ' || pg_temp.said('V-2', 'account') || ' ' || (pg_temp.entry('V-1')).status, 'pending approved same received', 'once its bill is approved it is the measure, and stays received');
select is(pg_temp.as_user(2, format('select public.reject_einvoice(%L, ''no'')::text', (select id from pg_temp.entry('V-1')))) || pg_temp.said('V-2', 'account'), 'first', 'until it is rejected itself');
do $do$ begin update public.einvoice_inbox set status = 'received', reject_reason = '', decided_by = null, decided_at = null where id = (select id from pg_temp.entry('V-1')); end $do$;
-- every account of the new entry has to be one of the last bill's, and a number that is no IBAN is one with its bank
do $do$ begin
  perform pg_temp.upload('B-1', 10000, 2000, p_day => '2026-12-10'), pg_temp.match('B-1', 805);
  perform pg_temp.pay('{"iban": "DE02120300000000202051", "account_number": "DE89 3704 0044 0532 0130 00"}'), pg_temp.arrives(641, 'B-2', '2026-12-10');
end $do$;
select is(pg_temp.said('B-2', 'account'), 'changed', 'one account more than on the last bill, a file, is another account');
do $do$ begin perform pg_temp.match('B-2', 806), pg_temp.arrives(642, 'B-3', '2026-12-11'), pg_temp.match('B-3', 807), pg_temp.upload('B-4', 10000, 2000, p_day => '2026-12-11'); end $do$;
select is(pg_temp.said('B-4', 'account'), 'same', 'one account less, in a file, is a known one');
do $do$ begin perform pg_temp.pay('{"iban": "DE02120300000000202051", "bank_code": "12030000"}'), pg_temp.arrives(643, 'B-5', '2026-12-11'); end $do$;
select is(pg_temp.said('B-5', 'account'), 'same', 'the bank code of an IBAN does not count');
do $do$ begin
  perform pg_temp.pay('{"account_number": "0012 345678", "bank_code": "20-20-20"}'), pg_temp.arrives(644, 'C-1', '2026-12-12'), pg_temp.match('C-1', 808), pg_temp.arrives(645, 'C-2', '2026-12-12');
  perform pg_temp.pay('{"account_number": "0012345678", "bank_code": "303030"}'), pg_temp.arrives(646, 'C-3', '2026-12-12');
  perform pg_temp.pay('{"account_number": "0012345678"}'), pg_temp.arrives(647, 'C-4', '2026-12-12');
  perform pg_temp.upload('D-1', 10000, 2000, p_iban => '0012345678/202020'), pg_temp.upload('D-2', 10000, 2000, p_iban => '0012345678/303030'),
    pg_temp.upload('D-3', 10000, 2000, p_iban => '0012345678'), pg_temp.upload('D-4', 10000, 2000, p_iban => '0012345678/COBADEFF');
end $do$;
select is(pg_temp.said('C-2', 'account'), 'same', 'the same number at the same bank');
select is(pg_temp.said('C-3', 'account'), 'changed', 'the same number at another bank');
select is(pg_temp.said('C-4', 'account'), 'changed', 'the same number without its bank');
select is(pg_temp.said('D-1', 'account'), 'same', 'a file with that number and bank');
select is(pg_temp.said('D-2', 'account'), 'changed', 'a file with another bank');
select is(pg_temp.said('D-3', 'account'), 'changed', 'a file without the bank');
select is(pg_temp.said('D-4', 'account'), 'changed', 'a file that names the bank by its BIC');
select is(pg_temp.said('C-2', 'accounts') || pg_temp.said('D-2', 'accounts') || pg_temp.said('B-5', 'accounts'),
          '[{"account": "0012345678", "bank_code": "202020"}][{"account": "0012345678", "bank_code": "303030"}][{"account": "DE02120300000000202051", "bank_code": null}]', 'the reader names each account with the code of its bank');
do $do$ begin
  perform pg_temp.pay('{"account_number": "0012345678", "bank_code": "202020"}');
  perform pg_temp.arrives(648, 'E-1', '2026-12-13'), pg_temp.upload('E-1', 10000, 2000, p_iban => '0012345678', p_day => '2026-12-13');
  perform pg_temp.arrives(649, 'E-2', '2026-12-13'), pg_temp.upload('E-2', 10000, 2000, p_iban => '0012345678/202020', p_day => '2026-12-13');
  perform pg_temp.upload('E-3', 10000, 2000, p_iban => '0012345678/303030', p_day => '2026-12-13'), pg_temp.arrives(650, 'E-3', '2026-12-13');
end $do$;
select is(pg_temp.said('E-1', 'check_reasons') || pg_temp.said('E-2', 'check_reasons') || pg_temp.said('E-3', 'check_reasons'), '["pay_to"][]["pay_to"]',
          'a file and the delivered invoice agree on the number and its bank, or the entry is marked');
select is(public.einvoice_file_accounts('<r:I xmlns:r="urn:r"><r:M><r:PayeePartyCreditorFinancialAccount><r:ProprietaryID>77 1</r:ProprietaryID></r:PayeePartyCreditorFinancialAccount>'
            || '<r:PayeeSpecifiedCreditorFinancialInstitution><r:BICID>COBADEFF</r:BICID><r:GermanBankleitzahlID>370 400 44</r:GermanBankleitzahlID></r:PayeeSpecifiedCreditorFinancialInstitution></r:M>'
            || '<r:M><r:PayeePartyCreditorFinancialAccount><r:IBANID>de02 1203 0000 0000 2020 51</r:IBANID></r:PayeePartyCreditorFinancialAccount>'
            || '<r:PayeeSpecifiedCreditorFinancialInstitution><r:BICID>BYLADEM1001</r:BICID></r:PayeeSpecifiedCreditorFinancialInstitution></r:M></r:I>'),
          array['771 37040044', 'DE02120300000000202051'], 'a CII file names the bank beside each of its accounts');
select is(public.einvoice_pay_to_accounts('{"account_number": "12 3", "bic": "COBA DEFF"}') || public.einvoice_pay_to_accounts('{"account_number": "12 3", "bic": "COBADEFF", "bank_code": "37-04"}'),
          array['123 COBADEFF', '123 3704'], 'an invoice names the bank by its code, or by its BIC when it states no code');
select is(array[public.einvoice_file_agrees_on_account(pg_temp.file('a', '5/COBADEFF'), '{"account_number": "5", "bic": "COBADEFF"}'),
                public.einvoice_file_agrees_on_account(pg_temp.file('a', '5'), '{"account_number": "5"}'),
                public.einvoice_file_agrees_on_account(pg_temp.file('a', '5'), '{"account_number": "5", "bank_code": "1"}'),
                public.einvoice_file_agrees_on_account(pg_temp.file('a', '5/1'), '{"account_number": "5"}')], array[true, true, false, false], 'a number is the same account with the same bank, or where neither side names one');
select is(public.einvoice_file_accounts('<I><A><PayeePartyCreditorFinancialAccount><ProprietaryID>5</ProprietaryID></PayeePartyCreditorFinancialAccount><PayeeSpecifiedCreditorFinancialInstitution><BICID>COBADEFF</BICID></PayeeSpecifiedCreditorFinancialInstitution></A>'
            || '<PayeeFinancialAccount><ID>6</ID><FinancialInstitutionBranch><FinancialInstitution><ID>BYLADEM1001</ID></FinancialInstitution></FinancialInstitutionBranch></PayeeFinancialAccount></I>'),
          array['5 COBADEFF', '6 BYLADEM1001'], 'by its BIC where a file names nothing else');
-- the last bill is one that was in its purchase when that was approved, or one that is matched
do $do$ declare v text; begin
  perform pg_temp.upload('G-1', 10000, 2000, p_day => '2026-12-20');
  v := pg_temp.bill('G-1'); perform pg_temp.linked('G-1', v), pg_temp.decided(v, true);
  perform pg_temp.pay('{"iban": "DE02120300000000202051"}'), pg_temp.arrives(691, 'G-2', '2026-12-20'), pg_temp.arrives(692, 'G-3', '2026-12-20');
  perform pg_temp.pay('{"iban": "DE89370400440532013000"}'), pg_temp.arrives(693, 'G-4', '2026-12-20');
end $do$;
select is((pg_temp.entry('G-1')).status || ' ' || pg_temp.said('G-2', 'account') || ' ' || pg_temp.said('G-4', 'account'), 'received changed same', 'a file in an approved bill is the measure of a delivered invoice');
do $do$ declare v text; begin perform pg_temp.upload('G-5', 10000, 2000, p_iban => 'DE02 1203 0000 0000 2020 51', p_day => '2026-12-21'); v := pg_temp.bill('G-5'); perform pg_temp.decided(v, true), pg_temp.linked('G-5', v); end $do$;
select is((pg_temp.entry('G-5')).status || ' ' || pg_temp.said('G-2', 'account') || ' ' || pg_temp.said('G-4', 'account'), 'received changed same', 'a file linked after the approval is not');
do $do$ declare v text := pg_temp.bill('G-3'); begin perform pg_temp.decided(v, true), pg_temp.linked('G-3', v); end $do$;
select is((pg_temp.entry('G-3')).status || ' ' || pg_temp.said('G-2', 'account'), 'received changed', 'nor is a delivered invoice linked after it');
select is(pg_temp.match('G-5', 809) || pg_temp.said('G-2', 'account') || ' ' || pg_temp.said('G-4', 'account'), 'same changed', 'until somebody who may decide it has matched it');
do $do$ declare v text; begin perform pg_temp.upload('G-6', 10000, 2000, p_day => '2026-12-22'); v := pg_temp.bill('G-6'); perform pg_temp.decided(v, true, 'G-6'); end $do$;
select is((pg_temp.of('G-6')).state || ' ' || pg_temp.said('G-2', 'account') || ' ' || pg_temp.match('G-6', 810) || pg_temp.said('G-2', 'account'), 'approved same changed',
          'nor one linked while its bill waited for approval, until it is matched');
do $do$ declare v text; begin
  perform pg_temp.upload('G-7', 10000, 2000, p_iban => 'DE02 1203 0000 0000 2020 51', p_day => '2026-12-23');
  v := pg_temp.bill('G-7'); perform pg_temp.linked('G-7', v), pg_temp.decided(v, true);
  perform pg_temp.unmarked('G-7', now());
end $do$;
select is(pg_temp.said('G-4', 'account'), 'changed', 'of a link that is not marked the time tells: there when the bill was approved');
do $do$ begin perform pg_temp.unmarked('G-7', now() - interval '1 hour'); end $do$;
select is(pg_temp.said('G-4', 'account'), 'same', 'made after the approval');
do $do$ begin perform pg_temp.unmarked('G-7', null); end $do$;
select is(pg_temp.said('G-4', 'account'), 'same', 'and without a time of the approval it is taken for later');
do $do$ declare d timestamptz; n int; begin
  foreach n in array array[8, 9] loop
    perform pg_temp.upload('G-' || n, 10000, 2000, p_iban => 'DE02 1203 0000 0000 2020 51', p_day => ('2026-12-' || 16 + n)::date);
    insert into public.events (id, workspace_id, type, action, actor_member_id, subject_member_id, payload, status, decided_at)
    values (pg_temp.u(822 + n), pg_temp.u(102), 'expense', 'created', pg_temp.u(202), pg_temp.u(202), '{"amount_cents": 12000, "category": "other", "note": "paid"}', 'confirmed', case n when 8 then now() end);
    perform pg_temp.linked('G-' || n, (select s.purchase_id::text from public.purchase_sources s where s.source_kind = 'expense_event' and s.source_id = pg_temp.u(822 + n)));
  end loop;
  perform pg_temp.unmarked('G-9', null);
end $do$;
select is(pg_temp.said('G-4', 'account'), 'same', 'an expense approved at no known time');
do $do$ begin perform pg_temp.unmarked('G-8', null); end $do$;
select is(pg_temp.said('G-4', 'account'), 'changed', 'one approved with its expense has the time of that');
do $do$ begin perform pg_temp.unmarked('G-8', now() - interval '1 hour'), pg_temp.unmarked('G-9', null, now()); end $do$;
select is(pg_temp.said('G-4', 'account'), 'changed', 'an older one the time that was kept of it');


-- ── taking over ─────────────────────────────────────────────────────────────────────────────────────────
-- from here on the buyer has purchases and no e-invoicing
do $do$ begin perform pg_temp.flags('{"einvoiceCustomerDelivery": false}'); perform pg_temp.arrives(660 + n, 'T-' || n, '2026-12-07') from generate_series(1, 16) n; end $do$;
select is(pg_temp.said('T-1', 'origin'), 'linked', 'a delivered invoice is read without e-invoicing');
select is(pg_temp.take(3, 'T-1', 901), 'ERR DKN01', 'the right to see the finances alone takes nothing over');
select is(pg_temp.take(5, 'T-1', 901), 'ERR DKN01', 'nor does another business');
select is(pg_temp.take(2, 'T-1', 901, p_client => true), 'ERR DKN01', 'nor an assistant');
select is(pg_temp.take(7, 'no such number', 901), 'ERR DKN01', 'nor is an unknown entry');
select is(pg_temp.take(7, 'T-1', null), 'ERR DK409', 'taking over needs a request');
do $do$ begin perform pg_temp.flags('{"purchases": false}'); end $do$;
select is(pg_temp.take(7, 'T-1', 901), 'ERR 0A000', 'nor without purchases');
do $do$ begin perform pg_temp.flags('{"purchases": true}'); end $do$;
select is(pg_temp.take(7, 'T-1', 901, jsonb_build_object('supplier_id', pg_temp.u(402))), 'ERR DKG11', 'nor for another supplier than the entry''s');
select is((select count(*)::int from public.purchase_documents where original_reference = 'T-1'), 0, 'none of these left a draft');
select is(pg_temp.take(7, 'T-1', 902), 'created ' || (pg_temp.of('T-1')).id, 'whoever records bills takes it over');
select is((select row(d.kind, d.state, d.supplier_id = pg_temp.u(401), d.original_reference)::text from pg_temp.of('T-1') d), '(bill,draft,t,T-1)', 'as a draft bill of the supplier it came from, linked to the entry');
select is(pg_temp.take(2, 'T-1', 903), 'there ' || (pg_temp.of('T-1')).id, 'a second person finds that draft');
select is(pg_temp.take(7, 'T-1', 902), 'there ' || (pg_temp.of('T-1')).id, 'and so does the first who asks again');
select is((select count(*)::int from public.purchase_documents where original_reference = 'T-1'), 1, 'there is one draft');
select is(pg_get_functiondef('public.link_purchase_source_v1(uuid,uuid,text,uuid,integer,uuid)'::regprocedure) ~ 'einvoice_inbox\s+where id = p_source_id and workspace_id = p_workspace_id for update;', true,
          'linking an entry by hand holds it as well');
select is((pg_temp.entry('T-1')).status, 'received', 'a draft decides nothing');
select is(pg_temp.decided((pg_temp.of('T-1')).id::text, true), 'pending approved', 'the owner approves the bill');
select is((select row(e.status, e.decided_by = pg_temp.u(202), e.decided_at is not null, e.matched_event_id)::text from pg_temp.entry('T-1') e), '(matched,t,t,)', 'and with it the entry is matched, by the owner');
select is(pg_temp.as_user(2, format('select public.reject_einvoice(%L, ''no'')::text', (select id from pg_temp.entry('T-1')))), 'ERR DKD01', 'it is decided then');
select is(pg_temp.match('T-1', 811), 'ERR DKD01', 'for a match too');
select is((pg_temp.entry('V-1')).status, 'received', 'a file in an approved bill stays as it was');
select is(pg_temp.take(7, 'F-100', 904, jsonb_build_object('kind', 'bill', 'original_document_id', current_setting('t.typed'))), 'created ' || (pg_temp.of('F-100')).id, 'a credit note is taken over');
select is((select d.kind || ' ' || d.original_document_id from pg_temp.of('F-100') d), 'credit_note ' || current_setting('t.typed'), 'as a credit note on its bill, whatever was asked for');
-- decided without a purchase, and by another way
select is(pg_temp.match('T-2', 812) || (pg_temp.entry('T-2')).status, 'matched', 'a delivered invoice is matched with an expense, without e-invoicing');
select is(pg_temp.as_user(2, format('select public.reject_einvoice(%L, ''no'')::text', (select id from pg_temp.entry('T-3')))) || (pg_temp.entry('T-3')).status, 'rejected', 'and rejected');
select is(pg_temp.take(7, 'T-3', 905), 'ERR DKD01', 'a rejected one is not taken over');
do $do$ begin perform set_config('t.hand', pg_temp.bill('T-4'), false), pg_temp.decided(current_setting('t.hand'), true); perform set_config('t.waits', pg_temp.waiting(2), false); end $do$;
select is(pg_temp.linked('T-4', current_setting('t.hand')) || (pg_temp.entry('T-4')).status, current_setting('t.hand') || 'received', 'who records bills alone links it to a bill approved before and decides nothing');
select is(pg_temp.waiting(2), current_setting('t.waits'), 'it waits on for whoever may decide');
select is(pg_temp.linked('T-4', current_setting('t.hand'), 2) || (pg_temp.entry('T-4')).status, current_setting('t.hand') || 'matched', 'who may, and links it again, decides it');
do $do$ begin
  perform set_config('t.hand', pg_temp.bill('T-10'), false), pg_temp.decided(current_setting('t.hand'), true);
  update public.workspaces set role_permissions = '{"admin": ["viewFinances", "approveExpenses", "managePurchases"], "member": ["managePurchases"]}' where id = pg_temp.u(102);
  perform pg_temp.linked('T-10', current_setting('t.hand'), 3);
  update public.workspaces set role_permissions = '{"admin": ["viewFinances"], "member": ["managePurchases"]}' where id = pg_temp.u(102);
end $do$;
select is((select row(e.status, right(e.decided_by::text, 3), right(d.decided_by_member_id::text, 3))::text from pg_temp.entry('T-10') e, pg_temp.of('T-10') d), '(matched,203,202)',
          'linked by somebody who may decide it is matched at once, in their name and not in that of who approved the bill');
do $do$ begin perform set_config('t.hand', pg_temp.bill('T-13'), false), pg_temp.decided(current_setting('t.hand'), true), pg_temp.linked('T-13', current_setting('t.hand')); end $do$;
select is(pg_temp.match('T-13', 825) || ' ' || (pg_temp.entry('T-13')).status || pg_temp.as_user(2, format('select public.reject_einvoice(%L, ''no'')::text', (select id from pg_temp.entry('T-13')))) || (pg_temp.entry('T-13')).status,
          'ERR DKD01 receivedrejected', 'linked after the approval by who records bills alone, it is matched with no other expense and rejected by who may decide');
do $do$ begin perform set_config('t.waits', pg_temp.waiting(2), false), pg_temp.decided(pg_temp.bill('T-15'), true, 'T-15'); end $do$;
select is((pg_temp.of('T-15')).state || ' ' || (pg_temp.entry('T-15')).status || ' ' || pg_temp.waiting(2), 'approved received ' || current_setting('t.waits'), 'linked while the bill waited, the approval does not decide it and it waits on');
select is(pg_temp.as_user(2, format('select public.reject_einvoice(%L, ''no'')::text', (select id from pg_temp.entry('T-15')))) || (pg_temp.entry('T-15')).status, 'rejected', 'who may decide it does');
do $do$ begin
  perform pg_temp.take(7, 'T-16', 912);
  update public.purchase_sources set linked_after_draft = null where source_id = (select id from pg_temp.entry('T-16'));
end $do$;
select is(pg_temp.decided((pg_temp.of('T-16')).id::text, true) || ' ' || (pg_temp.entry('T-16')).status, 'pending approved matched', 'an entry whose link is not marked is matched with the approval');
-- while the purchase it is in is to be decided, that purchase decides
do $do$ begin perform pg_temp.take(7, 'T-11', 910), pg_temp.take(7, 'V-2', 911, jsonb_build_object('supplier_id', pg_temp.u(403))); end $do$;
select is(pg_temp.as_user(2, format('select public.reject_einvoice(%L, ''no'')::text', (select id from pg_temp.entry('T-11')))), 'ERR DKD01', 'an entry in a draft is not rejected');
select is(pg_temp.match('T-11', 821), 'ERR DKD01', 'nor matched with an expense');
select is((pg_temp.entry('T-11')).status, 'received', 'and stays as it is');
select is(pg_temp.as_user(2, format('select public.reject_einvoice(%L, ''no'')::text', (select id from pg_temp.entry('V-2')))) || (pg_temp.entry('V-2')).status, 'rejected', 'a file in a draft is, as before');
do $do$ begin
  insert into public.events (id, workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (pg_temp.u(822), pg_temp.u(102), 'expense', 'created', pg_temp.u(202), pg_temp.u(202), '{"amount_cents": 12000, "category": "other", "note": "paid"}', 'pending');
  perform pg_temp.linked('T-12', (select s.purchase_id::text from public.purchase_sources s where s.source_kind = 'expense_event' and s.source_id = pg_temp.u(822)));
end $do$;
select is((pg_temp.of('T-12')).kind || ' ' || pg_temp.match('T-12', 823), 'member_receipt ERR DKD01', 'an entry linked to the purchase of an expense is not matched with another one');
select is(pg_temp.as_user(2, format('select public.match_einvoice(%L, %L)::text', (select id from pg_temp.entry('T-12')), pg_temp.u(822))) || (pg_temp.entry('T-12')).status, 'matched', 'but with that one');
do $do$ begin update public.events set status = 'confirmed' where id = pg_temp.u(822); end $do$;
select is((pg_temp.of('T-12')).state || ' ' || (pg_temp.entry('T-12')).status, 'approved matched', 'and the purchase of that expense is approved');
do $do$ begin
  insert into public.events (id, workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (pg_temp.u(824), pg_temp.u(102), 'expense', 'created', pg_temp.u(202), pg_temp.u(202), '{"amount_cents": 12000, "category": "other", "note": "paid"}', 'confirmed');
  perform pg_temp.linked('T-14', (select s.purchase_id::text from public.purchase_sources s where s.source_kind = 'expense_event' and s.source_id = pg_temp.u(824)));
end $do$;
select is((pg_temp.of('T-14')).state || ' ' || pg_temp.match('T-14', 826) || ' ' || (pg_temp.entry('T-14')).status || pg_temp.as_user(2, format('select public.match_einvoice(%L, %L)::text', (select id from pg_temp.entry('T-14')), pg_temp.u(824))) || (pg_temp.entry('T-14')).status,
          'approved ERR DKD01 receivedmatched', 'an open entry of an approved purchase is matched with the expense of it and no other');
-- an entry decided otherwise, as by a decision of the same moment
do $do$ begin update public.einvoice_inbox set status = 'rejected', reject_reason = 'no', decided_at = now() where id = (select id from pg_temp.entry('T-11')); end $do$;
select is(pg_temp.decided((pg_temp.of('T-11')).id::text, true) || ' ' || (pg_temp.of('T-11')).state, 'pending ERR DKD01 pending', 'a bill whose entry is rejected is not approved');
do $do$ begin update public.einvoice_inbox set status = 'matched', matched_event_id = pg_temp.u(821), reject_reason = '' where id = (select id from pg_temp.entry('T-11')); end $do$;
select is(right(pg_temp.decided((pg_temp.of('T-11')).id::text, true), 9) || ' ' || (pg_temp.of('T-11')).state, 'ERR DKD01 pending', 'nor one whose entry is matched with another expense');
do $do$ begin update public.einvoice_inbox set status = 'received', matched_event_id = null, decided_at = null where id = (select id from pg_temp.entry('T-11')); end $do$;
select is(pg_temp.decided((pg_temp.of('T-11')).id::text, true) || ' ' || (pg_temp.entry('T-11')).status, 'ERR P0001 approved matched', 'with the entry open it is');
select is(pg_temp.take(7, 'T-5', 906) || pg_temp.decided((pg_temp.of('T-5')).id::text, false), 'created ' || (pg_temp.of('T-5')).id || 'pending rejected', 'a bill taken over is rejected');
select is(pg_temp.take(7, 'T-5', 907) || (pg_temp.entry('T-5')).status, 'ERR DKD01received', 'the entry is not taken over again and still open');
-- ── what waits ──────────────────────────────────────────────────────────────────────────────────────────
do $do$ begin update public.einvoice_inbox set status = 'rejected', decided_at = now() where workspace_id = pg_temp.u(102) and status = 'received' and invoice_number !~ '^(T|U|F-100)'; end $do$;
select is(pg_temp.waiting(2), '5', 'the four nobody took over wait, and the one whose bill was rejected; the files do not count without e-invoicing');
do $do$ begin perform pg_temp.take(7, 'T-6', 908); end $do$;
select is(pg_temp.waiting(2), '4', 'one taken over waits no more');
select is(pg_temp.waiting(3), 'absent', 'who may not decide is asked nothing');
select is(pg_temp.waiting(7), 'absent', 'nor who records bills alone');
do $do$ begin update public.workspaces set role_permissions = '{"admin": ["approveExpenses"], "member": ["managePurchases"]}' where id = pg_temp.u(102); end $do$;
select is(pg_temp.waiting(3), 'absent', 'nor who decides and may not see it');
do $do$ begin update public.workspaces set role_permissions = '{"admin": ["approveExpenses", "viewFinances"], "member": ["managePurchases"]}' where id = pg_temp.u(102); end $do$;
select is(pg_temp.waiting(3), '4', 'who may do both is');
do $do$ begin perform pg_temp.flags('{"einvoiceCustomerDelivery": true}'); end $do$;
select is(pg_temp.waiting(2) || ' ' || pg_temp.waiting(3), '7 7', 'with e-invoicing the three files count for everybody who may decide about them and see them');
do $do$ begin perform pg_temp.flags('{"purchases": false}'); end $do$;
select is(pg_temp.waiting(2) || ' ' || pg_temp.waiting(3), '3 3', 'without purchases the files alone');
do $do$ begin perform pg_temp.flags('{"purchases": true, "einvoiceCustomerDelivery": false}'); end $do$;
select is(pg_temp.as_user(2, format('select public.reject_einvoice(%L, ''no'')::text', (select id from pg_temp.entry('T-5')))) || (pg_temp.entry('T-5')).status || ' ' || pg_temp.waiting(2), 'rejected 3',
          'an entry whose bill was rejected is rejected as well, and waits no more');
-- ── a business is deleted ───────────────────────────────────────────────────────────────────────────────
-- no function deletes a business: the row is deleted, without the guards that keep its last owner and its issued invoices
alter table public.members disable trigger members_protect_last_owner;
alter table public.invoices disable trigger invoices_no_mutation;
select is(pg_temp.without(101, 'select pg_temp.holds(102)'), pg_temp.holds(102), 'without the seller the buyer has everything it had');
select is(pg_temp.without(101, 'select pg_temp.said(''T-7'', ''gross_cents'') || pg_temp.said(''T-1'', ''purchase.state'')'), '12000approved', 'and reads what was delivered and what it took over');
select is(pg_temp.without(101, 'select pg_temp.take(7, ''T-7'', 909) || pg_temp.decided((pg_temp.of(''T-7'')).id::text, true) || (pg_temp.entry(''T-7'')).status') ~ '^created [0-9a-f-]{36}pending approvedmatched$', true, 'and takes over what is open');
select is(pg_temp.without(102, 'select pg_temp.holds(101)'), pg_temp.holds(101), 'without the buyer the seller has everything it had');
select is(pg_temp.without(102, 'select pg_temp.holds(102)'), 'null', 'and nothing of the buyer is left');
select is(pg_temp.without(102, format('select pg_temp.as_user(6, %L)', format('select count(*)::text from public.invoice_link_deliveries_v1(%L)', pg_temp.u(101)))),
          (select count(*)::text from public.invoice_link_deliveries where workspace_id = pg_temp.u(101)), 'the seller still reads what it delivered');

-- the guards stand again: whatever runs after the last assertion meets them as they are
alter table public.invoices enable trigger invoices_no_mutation;
alter table public.members enable trigger members_protect_last_owner;
select * from finish();
rollback;
