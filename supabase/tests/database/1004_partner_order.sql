-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Two linked businesses keep one order: a sent quote, a confirmed sales order or a sent purchase order is proposed to the other
-- side with its terms alone, and accepting makes the other side's own document, once. Sessions of the seller, the buyer, a person
-- of the buyer without the right to purchase, an assistant and a third business. Rolled back.
begin;
select plan(81);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8001-%s', lpad((n + 509400000)::text, 12, '0'))::uuid
$f$;
-- a statement as user n (an assistant acting for them when p_client): its answer, or ERR, the code and the detail
create or replace function pg_temp.as_user(n int, p_sql text, p_client boolean default false) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')
    || case when p_client then '{"client_id": "assistant-orders"}'::jsonb else '{}'::jsonb end)::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := btrim('ERR ' || sqlstate || ' ' || coalesce(d, ''));
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
create or replace function pg_temp.today() returns date language sql as $f$ select public.workspace_today(pg_temp.u(101)) $f$;
create or replace function pg_temp.line(p_id int, p_text text, p_qty text, p_price text, p_unit text default 'piece', p_more jsonb default '{}') returns jsonb language sql as $f$
  select jsonb_build_object('line_id', pg_temp.u(p_id), 'description', p_text, 'quantity', p_qty, 'unit_price', p_price, 'basis', 'net',
    'supply', 'general', 'base_quantity', '1', 'unit', jsonb_build_object('code', p_unit, 'label', p_unit)) || p_more
$f$;
-- the quote of these lines saved by the seller, as a new one or as the next revision, and sent; its id
create or replace function pg_temp.quote(p_lines jsonb, p_quote uuid default null) returns uuid language plpgsql as $f$
declare v uuid := p_quote; r public.customer_quote_revisions; a text;
begin
  if v is not null then perform pg_temp.as_user(1, format('select public.amend_customer_quote_v1(%L, %L)::text', pg_temp.u(101), v)); end if;
  select * into r from public.customer_quote_revisions where quote_id = v and status = 'draft';
  a := pg_temp.as_user(1, format('select public.save_customer_quote_draft_v1(%L, %L, %L, %L, %L, %L, %L, %L, %L, %L)::text', pg_temp.u(101), v, r.draft_version,
    pg_temp.u(301), pg_temp.today(), pg_temp.today() + 30, 'their ref', '', 'an inner note', p_lines));
  if a like 'ERR%' then raise exception 'quote not saved: %', a; end if;
  v := (a::jsonb ->> 'quote_id')::uuid;
  select * into r from public.customer_quote_revisions where quote_id = v and status = 'draft';
  a := pg_temp.as_user(1, format('select public.send_customer_quote_v1(%L, %L, %s, %s)::text', pg_temp.u(101), v, r.revision, r.draft_version));
  if a like 'ERR%' then raise exception 'quote not sent: %', a; end if;
  return v;
end $f$;
-- the buyer's purchase order of these lines, sent; its id
create or replace function pg_temp.purchase(p_lines jsonb, p_req int, p_currency text default 'EUR') returns uuid language plpgsql as $f$
declare a text; v uuid;
begin
  a := pg_temp.as_user(2, format('select public.save_purchase_order_v1(%L, %L, 0, %L)::text', pg_temp.u(102), pg_temp.u(p_req),
    jsonb_build_object('supplier_id', pg_temp.u(401), 'currency', p_currency, 'note', 'our margin is 40', 'lines', p_lines)));
  if a like 'ERR%' then raise exception 'order not saved: %', a; end if;
  v := (a::jsonb ->> 'id')::uuid;
  perform pg_temp.as_user(2, format('select public.mark_purchase_order_sent_v1(%L, %L, 1, %L)::text', pg_temp.u(102), v, gen_random_uuid()));
  return v;
end $f$;
create or replace function pg_temp.propose(n int, p_ws int, p_kind text, p_doc uuid, p_rev int, p_client boolean default false) returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.propose_counterpart_v1(%L, %L, %L, %s, gen_random_uuid())::text', pg_temp.u(p_ws), p_kind, p_doc, p_rev), p_client)
$f$;
create or replace function pg_temp.accept(n int, p_ws int, p_doc uuid, p_version int, p_client boolean default false) returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.accept_counterpart_v1(%L, %L, %s, gen_random_uuid())::text', pg_temp.u(p_ws),
    (select o.id from public.interworkspace_orders o where p_doc in (o.quote_id, o.sales_order_id, o.purchase_order_id)), p_version), p_client)
$f$;
create or replace function pg_temp.refuse(n int, p_ws int, p_doc uuid, p_version int, p_reason text, p_client boolean default false) returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.refuse_counterpart_v1(%L, %L, %s, %L, gen_random_uuid())::text', pg_temp.u(p_ws),
    (select o.id from public.interworkspace_orders o where p_doc in (o.quote_id, o.sales_order_id, o.purchase_order_id)), p_version, p_reason), p_client)
$f$;
create or replace function pg_temp.row_of(p_doc uuid) returns public.interworkspace_orders language sql as $f$
  select o from public.interworkspace_orders o where p_doc in (o.quote_id, o.sales_order_id, o.purchase_order_id)
$f$;
-- what business p_ws reads of the order with this document, as user n
create or replace function pg_temp.reads(n int, p_ws int, p_doc uuid) returns jsonb language sql as $f$
  select e from jsonb_array_elements(pg_temp.as_user(n, format('select public.counterparts_v1(%L)::text', pg_temp.u(p_ws)))::jsonb) e
   where e ->> 'id' = (pg_temp.row_of(p_doc)).id::text
$f$;
create or replace function pg_temp.waits(n int, p_ws int) returns text language sql as $f$
  select coalesce((select e #>> '{orders,count}' from jsonb_array_elements(pg_temp.as_user(n, 'select public.my_waiting_v1()::text')::jsonb) e
    where e ->> 'workspace_id' = pg_temp.u(p_ws)::text), 'none')
$f$;
create or replace function pg_temp.purchases() returns int language sql as $f$ select count(*)::int from public.purchase_orders where workspace_id = pg_temp.u(102) $f$;
-- the bills, invoices, postings, requests and received invoices of both
create or replace function pg_temp.books() returns text language sql as $f$
  select concat_ws('|', (select count(*) from public.invoices where workspace_id in (pg_temp.u(101), pg_temp.u(102))),
    (select count(*) from public.ledger_entries where workspace_id in (pg_temp.u(101), pg_temp.u(102))),
    (select count(*) from public.purchase_documents where workspace_id in (pg_temp.u(101), pg_temp.u(102))),
    (select count(*) from public.events where workspace_id in (pg_temp.u(101), pg_temp.u(102))),
    (select count(*) from public.einvoice_inbox where workspace_id in (pg_temp.u(101), pg_temp.u(102))))
$f$;
create or replace function pg_temp.flag(p_ws int, p_key text, p_on boolean) returns void language sql as $f$
  update public.workspaces set feature_flags = feature_flags || jsonb_build_object(p_key, p_on) where id = pg_temp.u(p_ws)
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'partner-' || n || '@deskilo.test', '',
       now(), now(), now() from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, vat_id, legal_id, street, city, postal_code, address,
                               role_permissions, feature_flags)
select pg_temp.u(w), t, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(o), 'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
       '4 avenue de Castelnau, 34120 Pézenas', '{"admin": ["issueInvoices"], "member": []}',
       '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "customerQuotes": true, "salesOrders": true, "purchases": true,
         "supplyExpenses": true, "purchaseOrders": true, "stockManagement": true, "interWorkspaceOrders": true}'
  from (values (101, 'Seller', 1), (102, 'Buyer', 2), (103, 'Third', 5), (104, 'Fourth', 4)) x(w, t, o);
update public.workspaces set vat_regime_confirmed_at = now() where id in (pg_temp.u(101), pg_temp.u(102));
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'), (pg_temp.u(202), pg_temp.u(102), pg_temp.u(2), true, true, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(102), pg_temp.u(3), false, false, 'active', '2026-01-01'), (pg_temp.u(205), pg_temp.u(103), pg_temp.u(5), true, true, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(104), pg_temp.u(4), true, true, 'active', '2026-01-01');
insert into public.members (id, workspace_id, status) values (pg_temp.u(301), pg_temp.u(101), 'customer'), (pg_temp.u(304), pg_temp.u(104), 'customer');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from) values
  (pg_temp.u(311), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01') on conflict do nothing;
insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u(401), pg_temp.u(102), 'S1', 'Seller'), (pg_temp.u(404), pg_temp.u(104), 'S1', 'Seller');
insert into public.billing_party_links (id, workspace_id, member_id, target_workspace_id, state, request_id, requested_by, decided_at) values
  (pg_temp.u(501), pg_temp.u(101), pg_temp.u(301), pg_temp.u(102), 'confirmed', pg_temp.u(591), pg_temp.u(201), now());
do $do$ begin perform pg_temp.as_user(1, format('select public.billing_party_save_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(301),
  '{"company": "Buyer", "street": "1 rue du Port", "postal_code": "34120", "city": "Pézenas", "country_code": "FR"}'::jsonb)); end $do$;
create temp table t (k text primary key, id uuid);
create temp table money as select pg_temp.books() as before;
insert into t values ('q', pg_temp.quote(jsonb_build_array(pg_temp.line(1, 'Oak desk', '4', '746.5'), pg_temp.line(2, 'Lamp', '2', '200', 'crate'), pg_temp.line(3, 'Assembly', '1', '114'))));

-- one link confirmed: refused
select is(pg_temp.propose(1, 101, 'quote', (select id from t where k = 'q'), 1), 'ERR DKQ18 no_link', 'with one of the two links nothing is proposed');
select is((select count(*)::int from public.interworkspace_orders), 0, 'and nothing is written');
insert into public.party_links (id, workspace_id, subject_kind, supplier_id, target_workspace_id, state, request_id, requested_by, decided_at) values
  (pg_temp.u(502), pg_temp.u(102), 'supplier', pg_temp.u(401), pg_temp.u(101), 'confirmed', pg_temp.u(592), pg_temp.u(202), now());

-- the feature off on either side; an assistant; a quote of another business
do $do$ begin perform pg_temp.flag(102, 'interWorkspaceOrders', false); end $do$;
select is(pg_temp.propose(1, 101, 'quote', (select id from t where k = 'q'), 1), 'ERR DKQ18 feature', 'with the feature off at the buyer nothing is proposed');
do $do$ begin perform pg_temp.flag(102, 'interWorkspaceOrders', true); perform pg_temp.flag(101, 'interWorkspaceOrders', false); end $do$;
select is(pg_temp.propose(1, 101, 'quote', (select id from t where k = 'q'), 1), 'ERR DKQ18 feature', 'nor with it off at the seller');
select is(pg_temp.waits(1, 101), 'none', 'and what waits there is as before');
do $do$ begin perform pg_temp.flag(101, 'interWorkspaceOrders', true); end $do$;
select is(pg_temp.propose(1, 101, 'quote', (select id from t where k = 'q'), 1, true), 'ERR DKQ07', 'an assistant proposes nothing');
select is(pg_temp.propose(5, 103, 'quote', (select id from t where k = 'q'), 1), 'ERR DKQ01', 'a third business does not find the quote');

-- a quote of two revisions
select is(pg_temp.propose(1, 101, 'quote', (select id from t where k = 'q'), 1)::jsonb - 'id', '{"state": "proposed", "version": 1}', 'a sent quote is proposed');
select is(pg_temp.propose(1, 101, 'quote', (select id from t where k = 'q'), 1)::jsonb ->> 'version', '1', 'proposed again after a lost answer it is the same version');
select is((select array_agg(k order by k collate "C") from jsonb_object_keys(pg_temp.reads(2, 102, (select id from t where k = 'q')) -> 'payload') k),
  array['currency', 'issued_on', 'lines', 'net_cents', 'reference', 'valid_until'], 'the buyer reads the terms with exactly the allowed keys');
select is((select array_agg(distinct k order by k) from jsonb_array_elements(pg_temp.reads(2, 102, (select id from t where k = 'q')) #> '{payload,lines}') l, jsonb_object_keys(l) k),
  array['description', 'id', 'quantity', 'unit', 'unit_price_cents'], 'and so does each line');
select ok(pg_temp.reads(2, 102, (select id from t where k = 'q'))::text not like all (array['%' || (select id from t where k = 'q') || '%', '%inner note%', '%their ref%',
  '%' || pg_temp.u(301) || '%', '%' || pg_temp.u(201) || '%', '%' || pg_temp.u(101) || '%']), 'the buyer reads no id of the quote, no note, no customer and no person of the seller');
select is(pg_temp.waits(2, 102), '1', 'the proposal waits for the buyer');
select is(pg_temp.waits(3, 102), 'none', 'and not for a person who may not purchase');
select is(pg_temp.waits(1, 101), '0', 'nor for the seller');
select is(pg_temp.as_user(3, format('select public.counterparts_v1(%L)::text', pg_temp.u(102))), '[]', 'a person without the right reads none');
select is(pg_temp.as_user(5, format('select public.counterparts_v1(%L)::text', pg_temp.u(103))), '[]', 'a third business reads none of its own');
select is(pg_temp.as_user(5, format('select public.counterparts_v1(%L)::text', pg_temp.u(102))), '[]', 'and none of the buyer''s');
select is(pg_temp.as_user(2, format('select public.counterparts_v1(%L)::text', pg_temp.u(102)), true), 'ERR DKN01', 'an assistant reads none');
select is(pg_temp.as_user(2, 'select count(*)::text from public.interworkspace_orders'), 'ERR 42501', 'the table itself is not read');
select is(pg_temp.accept(3, 102, (select id from t where k = 'q'), 1), 'ERR 42501', 'a person without the right to purchase accepts nothing');
select is(pg_temp.accept(2, 102, (select id from t where k = 'q'), 1, true), 'ERR 42501', 'nor does an assistant');
select is(pg_temp.accept(5, 103, (select id from t where k = 'q'), 1), 'ERR DKQ01', 'a third business does not find the proposal');
select is(pg_temp.accept(1, 101, (select id from t where k = 'q'), 1), 'ERR DKQ01', 'and the seller does not accept its own');
select is(pg_temp.refuse(2, 102, (select id from t where k = 'q'), 1, '  '), 'ERR DKQ06 reason', 'asking for a change needs a reason');
select is(pg_temp.refuse(2, 102, (select id from t where k = 'q'), 1, 'A bit less, please', true), 'ERR 42501', 'an assistant asks for none');
select is(pg_temp.refuse(2, 102, (select id from t where k = 'q'), 1, 'A bit less, please')::jsonb ->> 'state', 'refused', 'the buyer asks for a change');
select is(pg_temp.reads(1, 101, (select id from t where k = 'q')) ->> 'reason', 'A bit less, please', 'the seller reads the note');
select is((select q.status || (select count(*) from public.customer_quote_decisions d where d.quote_id = q.id) from public.customer_quotes q where q.id = (select id from t where k = 'q')),
  'sent0', 'the quote stays sent, and no answer is recorded on it');
do $do$ begin perform pg_temp.quote(jsonb_build_array(pg_temp.line(1, 'Oak desk', '4', '650'), pg_temp.line(2, 'Lamp', '2', '200', 'crate'), pg_temp.line(3, 'Assembly', '1', '114')), (select id from t where k = 'q')); end $do$;
select is(pg_temp.propose(1, 101, 'quote', (select id from t where k = 'q'), 1), 'ERR DKQ20 stale', 'the older revision is not proposed any more');
select is(pg_temp.propose(1, 101, 'quote', (select id from t where k = 'q'), 2)::jsonb ->> 'version', '2', 'the new one is the next version of the same proposal');
select is(pg_temp.reads(2, 102, (select id from t where k = 'q')) #> '{versions,1,change}', jsonb_build_object('net_cents_before', 350000, 'dates', false, 'added', '[]'::jsonb,
  'removed', '[]'::jsonb, 'changed', jsonb_build_array(pg_temp.u(1))), 'with what changed');
select is(pg_temp.reads(2, 102, (select id from t where k = 'q')) #>> '{versions,0,payload,net_cents}', '350000', 'and the earlier version stays readable');
select is(pg_temp.accept(2, 102, (select id from t where k = 'q'), 1), 'ERR DKQ20 stale', 'accepting the version read before is refused');
-- a revision sent while the buyer accepts the older one
do $do$ begin perform pg_temp.quote(jsonb_build_array(pg_temp.line(1, 'Oak desk', '4', '650'), pg_temp.line(2, 'Lamp', '2', '200', 'crate'), pg_temp.line(3, 'Fitting', '1', '114')), (select id from t where k = 'q')); end $do$;
select is(pg_temp.accept(2, 102, (select id from t where k = 'q'), 2), 'ERR DKQ20 stale', 'a revision sent while the buyer accepts the older one is refused');
select is(pg_temp.purchases(), 0, 'and no order is made');
do $do$ begin perform pg_temp.propose(1, 101, 'quote', (select id from t where k = 'q'), 3); end $do$;
create temp table said as select pg_temp.accept(2, 102, (select id from t where k = 'q'), 3)::jsonb as j;
select is((select j ->> 'state' from said), 'linked', 'the buyer accepts the current one');
select is((select concat_ws(' ', o.state, o.sent_via, o.currency, sum(l.quantity * l.unit_price_cents)::bigint, count(*)) from public.purchase_orders o
  join public.purchase_order_lines l on l.order_id = o.id where o.workspace_id = pg_temp.u(102) group by o.id), 'sent linked EUR 311400 3', 'one purchase order of 3,114.00 is made and ordered');
select is((select l.description || '/' || l.unit from public.purchase_order_lines l where l.workspace_id = pg_temp.u(102) and l.line_no = 2), 'Lamp · crate/', 'a unit the buyer does not know stands in the description');
select is((select concat_ws(' ', q.status, d.decision, d.source, d.recorded_by_issuer, d.recorded_by_member_id is null) from public.customer_quotes q
  join public.customer_quote_decisions d on d.quote_id = q.id where q.id = (select id from t where k = 'q')), 'accepted accepted linked_business f t', 'the quote is accepted, by the linked business and no person of the seller');
select is(pg_temp.as_user(1, format('select public.customer_quote_v1(%L, %L) #>> ''{decision,recorded_by_issuer}''', pg_temp.u(101), (select id from t where k = 'q'))), 'false', 'and the quote says so');
select is(pg_temp.accept(2, 102, (select id from t where k = 'q'), 3)::jsonb, (select j from said), 'accepted twice after a lost answer: the same answer');
select is(pg_temp.purchases(), 1, 'and one document');
select is(pg_temp.refuse(2, 102, (select id from t where k = 'q'), 3, 'Too late'), 'ERR DKQ20 answered', 'what was accepted is not sent back');
select is((select count(*)::int from public.customer_orders where workspace_id = pg_temp.u(101)), 0, 'the seller''s order is not made for it');
insert into t select 's', (pg_temp.as_user(1, format('select public.create_order_from_quote_v1(%L, %L)::text', pg_temp.u(101), (select id from t where k = 'q')))::jsonb ->> 'order_id')::uuid;
select is(pg_temp.reads(1, 101, (select id from t where k = 'q')) #>> '{documents,sales_order}', (select id::text from t where k = 's'), 'the order the seller makes from the quote is its document');
select ok(pg_temp.reads(1, 101, (select id from t where k = 'q'))::text not like '%' || (select j ->> 'document_id' from said) || '%', 'and it reads no id of the buyer''s order');

-- a purchase order proposed to the seller
insert into t values ('p', pg_temp.purchase('[{"description": "Paper", "quantity": "3", "unit": "piece", "unit_price_cents": 1250}]', 701));
select is(pg_temp.propose(2, 102, 'purchase_order', (select id from t where k = 'p'), 2)::jsonb ->> 'state', 'proposed', 'a sent purchase order is proposed to the seller');
select ok(pg_temp.reads(1, 101, (select id from t where k = 'p'))::text not like '%margin%', 'without its note');
select is(pg_temp.waits(1, 101), '1', 'and waits there');
select is(pg_temp.accept(1, 101, (select id from t where k = 'p'), 1)::jsonb ->> 'kind', 'sales_order', 'the seller accepts it');
select is((select concat_ws(' ', o.status, o.subject_member_id = pg_temp.u(301), r.lines #>> '{0,description}', r.lines #>> '{0,quantity}', r.lines #>> '{0,unit_price}', jsonb_array_length(r.lines))
  from public.customer_orders o join public.customer_order_revisions r on r.order_id = o.id where o.id = (pg_temp.row_of((select id from t where k = 'p'))).sales_order_id),
  'draft t Paper 3 12.5 1', 'as an unconfirmed sales order for its customer with the lines and prices');
-- a sales order proposed to the buyer
insert into t select 'o', (pg_temp.as_user(1, format('select public.save_customer_order_draft_v1(%L, null, null, %L, %L, %L, '''', '''', %L)::text', pg_temp.u(101), pg_temp.u(301),
  pg_temp.today(), pg_temp.today() + 9, jsonb_build_array(pg_temp.line(11, 'Chair', '2', '80'))))::jsonb ->> 'order_id')::uuid;
do $do$ begin perform pg_temp.as_user(1, format('select public.confirm_customer_order_v1(%L, %L, 1, 1)::text', pg_temp.u(101), (select id from t where k = 'o'))); end $do$;
select is(pg_temp.propose(1, 101, 'sales_order', (select id from t where k = 'o'), 1)::jsonb ->> 'state', 'proposed', 'a confirmed sales order is proposed to the buyer');
select is(pg_temp.accept(2, 102, (select id from t where k = 'o'), 1)::jsonb ->> 'kind', 'purchase_order', 'the buyer accepts it');
select is((select concat_ws(' ', o.state, o.expected_on = pg_temp.today() + 9, l.description, trim_scale(l.quantity), l.unit_price_cents) from public.purchase_orders o join public.purchase_order_lines l on l.order_id = o.id
  where o.id = (pg_temp.row_of((select id from t where k = 'o'))).purchase_order_id), 'draft t Chair 2 8000', 'as a draft with the lines, and both ids are kept');

-- prices, currency and an answer after the link ended
insert into t values ('c', pg_temp.quote(jsonb_build_array(pg_temp.line(21, 'Screws', '100', '0.125'), pg_temp.line(22, 'Nails', '3', '0.125'))));
select is(pg_temp.propose(1, 101, 'quote', (select id from t where k = 'c'), 1), 'ERR DKQ19 line_1_price', 'a price in parts of a cent is refused with its line');
insert into t values ('d', pg_temp.purchase('[{"description": "Tape", "quantity": "1", "unit_price_cents": 100}]', 702, 'CHF'));
select is(pg_temp.propose(2, 102, 'purchase_order', (select id from t where k = 'd'), 2), 'ERR DKQ19 currency', 'another currency is refused');
insert into t values ('x', pg_temp.purchase('[{"description": "Ink", "quantity": "2", "unit_price_cents": 700}]', 703));
do $do$ begin perform pg_temp.propose(2, 102, 'purchase_order', (select id from t where k = 'x'), 2); end $do$;
insert into t values ('r', pg_temp.quote(jsonb_build_array(pg_temp.line(31, 'Rug', '1', '90'))));
do $do$ begin perform pg_temp.propose(1, 101, 'quote', (select id from t where k = 'r'), 1); perform pg_temp.as_user(1, format('select public.revoke_party_link_v1(%L)::text', pg_temp.u(502))); end $do$;
select is((select state from public.party_links where id = pg_temp.u(502)), 'revoked', 'the seller ends the link');
select is(pg_temp.accept(2, 102, (select id from t where k = 'r'), 1), 'ERR DKQ18 no_link', 'before the acceptance: refused');
select is((select (pg_temp.row_of(id)).state || (select status from public.customer_quotes q where q.id = t.id) || pg_temp.purchases() from t where k = 'r'), 'proposedsent5', 'and nothing is written');
select is(pg_temp.waits(2, 102), '0', 'nothing waits for an answer any more');
select is(pg_temp.reads(2, 102, (select id from t where k = 'q')) ->> 'state', 'ended', 'after it: the order reads as ended');
select is(pg_temp.reads(2, 102, (select id from t where k = 'q')) #>> '{documents,purchase_order}', (select j ->> 'document_id' from said), 'and the buyer''s document stays');
select is(pg_temp.reads(1, 101, (select id from t where k = 'q')) #>> '{documents,quote}', (select id::text from t where k = 'q'), 'as does the seller''s');
-- A proposal belongs to the two businesses it was made between: the same customer, then the same supplier, is linked to a fourth
-- business, and later to the first one again.
create or replace function pg_temp.join_up(p_from int, p_seller int, p_customer int, p_buyer int, p_supplier int) returns void language sql as $f$
  update public.billing_party_links set state = 'revoked', revoked_at = now() where state = 'confirmed';
  update public.party_links set state = 'revoked', revoked_at = now() where state = 'confirmed';
  insert into public.billing_party_links (id, workspace_id, member_id, target_workspace_id, state, request_id, decided_at)
  values (pg_temp.u(p_from), pg_temp.u(p_seller), pg_temp.u(p_customer), pg_temp.u(p_buyer), 'confirmed', pg_temp.u(p_from + 50), now());
  insert into public.party_links (id, workspace_id, subject_kind, supplier_id, target_workspace_id, state, request_id, decided_at)
  values (pg_temp.u(p_from + 1), pg_temp.u(p_buyer), 'supplier', pg_temp.u(p_supplier), pg_temp.u(p_seller), 'confirmed', pg_temp.u(p_from + 51), now());
$f$;
-- the answer of user n of p_ws to the proposal of p_doc between these two: accepting it, then sending it back
create or replace function pg_temp.answers(n int, p_ws int, p_doc uuid, p_seller int, p_buyer int) returns text language sql as $f$
  select concat_ws(' / ', pg_temp.as_user(n, format('select public.accept_counterpart_v1(%L, %L, %s, gen_random_uuid())::text', pg_temp.u(p_ws), o.id, o.version)),
    pg_temp.as_user(n, format('select public.refuse_counterpart_v1(%L, %L, %s, ''No'', gen_random_uuid())::text', pg_temp.u(p_ws), o.id, o.version)))
    from public.interworkspace_orders o where p_doc in (o.quote_id, o.purchase_order_id) and o.workspace_id = pg_temp.u(p_seller) and o.buyer_workspace_id = pg_temp.u(p_buyer)
$f$;
-- what user n reads in p_ws of the orders with this reference: state, version, number of versions
create or replace function pg_temp.reads_ref(n int, p_ws int, p_ref text) returns text language sql as $f$
  select string_agg(concat_ws(' ', e ->> 'state', e ->> 'version', jsonb_array_length(e -> 'versions'), e ->> 'can_answer'), ', ')
    from jsonb_array_elements(pg_temp.as_user(n, format('select public.counterparts_v1(%L)::text', pg_temp.u(p_ws)))::jsonb) e where e #>> '{payload,reference}' = p_ref
$f$;
create temp table refs as select (select reference from public.customer_quotes where id = (select id from t where k = 'r')) as r,
  (select coalesce(document_number, reference) from public.purchase_orders where id = (select id from t where k = 'x')) as x;
do $do$ begin perform pg_temp.join_up(601, 101, 301, 104, 404); end $do$;
select is(pg_temp.propose(1, 101, 'quote', (select id from t where k = 'r'), 1)::jsonb - 'id', '{"state": "proposed", "version": 1}', 'the customer is another business now: its proposal is a first version');
select is(pg_temp.reads_ref(4, 104, (select r from refs)), 'proposed 1 1 true', 'that business reads one version and no history');
select is(pg_temp.reads_ref(2, 102, (select r from refs)), 'ended 1 1 false', 'the earlier one reads its own version as ended and nothing of the new one');
select is(pg_temp.answers(2, 102, (select id from t where k = 'r'), 101, 102), 'ERR DKQ18 no_link / ERR DKQ18 no_link', 'and neither accepts it nor sends it back');
select is(pg_temp.answers(2, 102, (select id from t where k = 'r'), 101, 104), 'ERR DKQ01 / ERR DKQ01', 'nor finds the new one');
do $do$ begin perform pg_temp.join_up(611, 104, 304, 102, 401); end $do$;
select is(pg_temp.propose(2, 102, 'purchase_order', (select id from t where k = 'x'), 2)::jsonb - 'id', '{"state": "proposed", "version": 1}', 'the supplier is another business now: its proposal is a first version');
select is(pg_temp.reads_ref(4, 104, (select x from refs)), 'proposed 1 1 true', 'that business reads one version and no history');
select is(pg_temp.reads_ref(1, 101, (select x from refs)), 'ended 1 1 false', 'the earlier one reads its own version as ended');
select is(pg_temp.propose(2, 102, 'purchase_order', (select id from t where k = 'p'), 2), 'ERR DKQ20 answered', 'an order the earlier one accepted is not offered to another business');
select is(pg_temp.answers(1, 101, (select id from t where k = 'x'), 101, 102), 'ERR DKQ18 no_link / ERR DKQ18 no_link', 'and neither accepts it nor sends it back');
do $do$ begin perform pg_temp.join_up(621, 101, 301, 102, 401); end $do$;
select is(pg_temp.propose(1, 101, 'quote', (select id from t where k = 'r'), 1)::jsonb - 'id', '{"state": "proposed", "version": 2}', 'the first two linked again: their proposal goes on');
select is(pg_temp.reads_ref(2, 102, (select r from refs)), 'proposed 2 2 true', 'with its history');
select is(pg_temp.reads_ref(4, 104, (select r from refs)), 'ended 1 1 false', 'and the other business''s has ended');
select is(pg_temp.propose(2, 102, 'purchase_order', (select id from t where k = 'x'), 2)::jsonb - 'id', '{"state": "proposed", "version": 2}', 'the same from the purchase order');
select is(pg_temp.reads_ref(1, 101, (select x from refs)), 'proposed 2 2 true', 'with its history too');
select throws_ok(format('update public.interworkspace_orders set state = ''proposed'', answered_at = null, reason = '''' where quote_id = %L', (select id from t where k = 'r')), '23505', null,
  'a document has one order that is not ended');

select is(pg_temp.books(), (select before from money), 'no bill, invoice, posting, request or received invoice came of any of it');

select * from finish();
rollback;
