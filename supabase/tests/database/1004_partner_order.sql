-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Two linked businesses keep one order: a sent quote, a confirmed sales order or a sent purchase order is proposed to the other
-- side with its terms alone, and accepting makes the other side's own document, once. Sessions of the seller, the buyer, a person
-- of the buyer without the right to purchase, an assistant and a third business. Rolled back.
begin;
select plan(136);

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
create or replace function pg_temp.propose(n int, p_ws int, p_kind text, p_doc uuid, p_rev int, p_client boolean default false, p_partner int default null) returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.propose_counterpart_v1(%L, %L, %L, %L, %s, gen_random_uuid())::text', pg_temp.u(p_ws), p_kind, p_doc,
    pg_temp.u(coalesce(p_partner, case p_ws when 101 then 102 else 101 end)), p_rev), p_client)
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
select is(pg_temp.propose(1, 101, 'quote', (select id from t where k = 'q'), 1), 'ERR DKG01 {"feature": "interWorkspaceOrders"}', 'nor with it off at the seller, which hears that it is its own switch');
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
select is(pg_temp.accept(3, 102, (select id from t where k = 'q'), 1), 'ERR DKN01', 'a person without the right to purchase accepts nothing');
select is(pg_temp.accept(3, 102, gen_random_uuid(), 1), 'ERR DKN01', 'and is not told whether a proposal is there');
select is(pg_temp.accept(2, 102, (select id from t where k = 'q'), 1, true), 'ERR DKN01', 'nor does an assistant');
select is(pg_temp.accept(5, 103, (select id from t where k = 'q'), 1), 'ERR DKQ01', 'a third business does not find the proposal');
select is(pg_temp.accept(1, 101, (select id from t where k = 'q'), 1), 'ERR DKQ01', 'and the seller does not accept its own');
select is(pg_temp.refuse(2, 102, (select id from t where k = 'q'), 1, '  '), 'ERR DKQ06 reason', 'asking for a change needs a reason');
select is(pg_temp.refuse(2, 102, (select id from t where k = 'q'), 1, 'A bit less, please', true), 'ERR DKN01', 'an assistant asks for none');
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
select is(pg_temp.propose(1, 101, 'quote', (select id from t where k = 'r'), 1, p_partner => 104)::jsonb - 'id', '{"state": "proposed", "version": 1}', 'the customer is another business now: its proposal is a first version');
select is(pg_temp.reads_ref(4, 104, (select r from refs)), 'proposed 1 1 true', 'that business reads one version and no history');
select is(pg_temp.reads_ref(2, 102, (select r from refs)), 'ended 1 1 false', 'the earlier one reads its own version as ended and nothing of the new one');
select is(pg_temp.answers(2, 102, (select id from t where k = 'r'), 101, 102), 'ERR DKQ18 no_link / ERR DKQ18 no_link', 'and neither accepts it nor sends it back');
select is(pg_temp.answers(2, 102, (select id from t where k = 'r'), 101, 104), 'ERR DKQ01 / ERR DKQ01', 'nor finds the new one');
do $do$ begin perform pg_temp.join_up(611, 104, 304, 102, 401); end $do$;
select is(pg_temp.propose(2, 102, 'purchase_order', (select id from t where k = 'x'), 2, p_partner => 104)::jsonb - 'id', '{"state": "proposed", "version": 1}', 'the supplier is another business now: its proposal is a first version');
select is(pg_temp.reads_ref(4, 104, (select x from refs)), 'proposed 1 1 true', 'that business reads one version and no history');
select is(pg_temp.reads_ref(1, 101, (select x from refs)), 'ended 1 1 false', 'the earlier one reads its own version as ended');
select is(pg_temp.propose(2, 102, 'purchase_order', (select id from t where k = 'p'), 2, p_partner => 104), 'ERR DKQ20 answered', 'an order the earlier one accepted is not offered to another business');
select is(pg_temp.answers(1, 101, (select id from t where k = 'x'), 101, 102), 'ERR DKQ18 no_link / ERR DKQ18 no_link', 'and neither accepts it nor sends it back');
do $do$ begin perform pg_temp.join_up(621, 101, 301, 102, 401); end $do$;
select is(pg_temp.propose(1, 101, 'quote', (select id from t where k = 'r'), 1)::jsonb - 'id', '{"state": "proposed", "version": 2}', 'the first two linked again: their proposal goes on');
select is(pg_temp.reads_ref(2, 102, (select r from refs)), 'proposed 2 2 true', 'with its history');
select is(pg_temp.reads_ref(4, 104, (select r from refs)), 'ended 1 1 false', 'and the other business''s has ended');
select is(pg_temp.propose(2, 102, 'purchase_order', (select id from t where k = 'x'), 2)::jsonb - 'id', '{"state": "proposed", "version": 2}', 'the same from the purchase order');
select is(pg_temp.reads_ref(1, 101, (select x from refs)), 'proposed 2 2 true', 'with its history too');
-- one customer linked to two businesses at once: the proposal goes to the one that is named, and to no other
insert into public.billing_party_links (id, workspace_id, member_id, target_workspace_id, state, request_id, decided_at)
  values (pg_temp.u(631), pg_temp.u(101), pg_temp.u(301), pg_temp.u(104), 'confirmed', pg_temp.u(681), now());
insert into public.party_links (id, workspace_id, subject_kind, supplier_id, target_workspace_id, state, request_id, decided_at)
  values (pg_temp.u(632), pg_temp.u(104), 'supplier', pg_temp.u(404), pg_temp.u(101), 'confirmed', pg_temp.u(682), now());
select is(pg_temp.propose(1, 101, 'quote', (select id from t where k = 'r'), 1, p_partner => 103), 'ERR DKQ18 no_link', 'a business the customer is not linked to gets nothing');
select is(pg_temp.as_user(1, format('select public.propose_counterpart_v1(%L, ''quote'', %L, null, 1, gen_random_uuid())::text', pg_temp.u(101), (select id from t where k = 'r'))),
  'ERR DKQ18 no_link', 'and with no business named nobody does');
select is(pg_temp.reads_ref(2, 102, (select r from refs)), 'proposed 2 2 true', 'the standing proposal is as it was');
select is(pg_temp.propose(1, 101, 'quote', (select id from t where k = 'r'), 1, p_partner => 104)::jsonb ->> 'state', 'proposed', 'the second business is named');
select is(pg_temp.reads_ref(4, 104, (select r from refs)) || ' / ' || pg_temp.reads_ref(2, 102, (select r from refs)), 'proposed 2 2 true / ended 2 2 false', 'it goes there, and the first one''s has ended');
select is((select string_agg(e ->> 'partner_id', ',') from jsonb_array_elements(pg_temp.as_user(1, format('select public.counterparts_v1(%L)::text', pg_temp.u(101)))::jsonb) e
  where e #>> '{payload,reference}' = (select r from refs) and e ->> 'state' = 'proposed'), pg_temp.u(104)::text, 'the seller reads which business it stands with');
do $do$ begin update public.billing_party_links set state = 'revoked', revoked_at = now() where id = pg_temp.u(631);
  update public.party_links set state = 'revoked', revoked_at = now() where id = pg_temp.u(632); end $do$;
select throws_ok(format('update public.interworkspace_orders set state = ''proposed'', answered_at = null, reason = '''' where quote_id = %L', (select id from t where k = 'r')), '23505', null,
  'a document has one order that is not ended');

-- ── the switch of each side when a proposal is answered ──
create or replace function pg_temp.offered(p_lines jsonb) returns uuid language plpgsql as $f$
declare v uuid := pg_temp.quote(p_lines);
begin perform pg_temp.propose(1, 101, 'quote', v, 1); return v; end $f$;
insert into t values ('w', pg_temp.offered(jsonb_build_array(pg_temp.line(35, 'Stool', '1', '40'))));
do $do$ begin perform pg_temp.flag(102, 'interWorkspaceOrders', false); end $do$;
select is(pg_temp.accept(2, 102, (select id from t where k = 'w'), 1), 'ERR DKG01 {"feature": "interWorkspaceOrders"}', 'with its own switch off the buyer accepts nothing');
select is(pg_temp.refuse(2, 102, (select id from t where k = 'w'), 1, 'Not now')::jsonb ->> 'state', 'refused', 'but still sends back what waits');
do $do$ begin perform pg_temp.flag(102, 'interWorkspaceOrders', true); perform pg_temp.propose(1, 101, 'quote', (select id from t where k = 'w'), 1);
  perform pg_temp.flag(101, 'interWorkspaceOrders', false); end $do$;
select is(pg_temp.accept(2, 102, (select id from t where k = 'w'), 2), 'ERR DKQ18 feature', 'the switch of the other business is said as such');
do $do$ begin perform pg_temp.flag(101, 'interWorkspaceOrders', true); end $do$;

-- ── add to my items ──
insert into public.services (id, workspace_id, name, price_cents, supply_class, stockable) values
  (pg_temp.u(801), pg_temp.u(101), 'Oak desk', 30000, 'property', true), (pg_temp.u(802), pg_temp.u(101), 'Steel desk', 20000, 'property', true),
  (pg_temp.u(803), pg_temp.u(101), 'Assembly', 5000, 'general', false), (pg_temp.u(804), pg_temp.u(101), 'Pine desk', 10000, 'property', true);
insert into public.item_codes (workspace_id, item_id, code, kind) values (pg_temp.u(101), pg_temp.u(801), 'OAK-1', 'own'), (pg_temp.u(101), pg_temp.u(802), 'STEEL-1', 'own'),
  (pg_temp.u(101), pg_temp.u(804), 'PINE-1', 'own');
-- user n adds a line of the order with this document to the items of p_ws
create or replace function pg_temp.adds(n int, p_ws int, p_doc uuid, p_version int, p_line int, p_client boolean default false, p_request uuid default gen_random_uuid())
returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.add_counterpart_item_v1(%L, %L, %s, %L, %L)::text', pg_temp.u(p_ws), (pg_temp.row_of(p_doc)).id, p_version, pg_temp.u(p_line), p_request), p_client)
$f$;
create or replace function pg_temp.item(p_name text) returns uuid language sql as $f$ select id from public.services where workspace_id = pg_temp.u(102) and name = p_name $f$;
create or replace function pg_temp.items() returns int language sql as $f$ select count(*)::int from public.services where workspace_id = pg_temp.u(102) $f$;
-- what the buyer reads of each line's item, in the order of the lines
create or replace function pg_temp.lines_of(n int, p_doc uuid) returns text language sql as $f$
  select string_agg(l.e ->> 'item', ' ' order by l.i) from jsonb_array_elements(pg_temp.reads(n, 102, p_doc) -> 'lines') with ordinality l(e, i)
$f$;
insert into t values ('i', pg_temp.offered(jsonb_build_array(pg_temp.line(41, 'Oak desk', '2', '300', 'piece', jsonb_build_object('supply', 'goods', 'item_id', pg_temp.u(801))),
  pg_temp.line(42, 'Shelf', '1', '50', 'crate'), pg_temp.line(43, 'Assembly', '1', '50', 'piece', jsonb_build_object('service_id', pg_temp.u(803))), pg_temp.line(44, 'Lamp', '2', '20'),
  pg_temp.line(45, 'Fitting', '3', '30', 'h'))));
create temp table items as select pg_temp.items() as before;
select is(pg_temp.lines_of(2, (select id from t where k = 'i')), 'unmapped unmapped service unmapped service', 'the buyer reads which lines name no item of its own and which are services');
select is(pg_temp.reads(2, 102, (select id from t where k = 'i')) #>> '{payload,lines,0,article_code}', 'OAK-1', 'with the article code of the seller');
select is(pg_temp.reads(2, 102, (select id from t where k = 'i')) ->> 'can_add_items', 'true', 'and that it may add them');
select is(pg_temp.reads(1, 101, (select id from t where k = 'i')) ->> 'can_add_items', 'false', 'the seller adds none of its own proposal');
do $do$ begin update public.workspaces set role_permissions = '{"admin": ["issueInvoices"], "member": ["managePurchases"]}' where id = pg_temp.u(102); end $do$;
select is(pg_temp.reads(3, 102, (select id from t where k = 'i')) ->> 'can_add_items', 'false', 'who purchases and does not write the items is offered nothing');
select is(pg_temp.adds(3, 102, (select id from t where k = 'i'), 1, 41), 'ERR DKN01', 'and adds nothing: no right is lent');
do $do$ begin update public.workspaces set role_permissions = '{"admin": ["issueInvoices"], "member": []}' where id = pg_temp.u(102); end $do$;
select is(pg_temp.adds(3, 102, (select id from t where k = 'i'), 1, 41), 'ERR DKN01', 'nor does a person who may not purchase');
select is(pg_temp.adds(2, 102, (select id from t where k = 'i'), 1, 41, true), 'ERR DKN01', 'nor an assistant');
select is(pg_temp.adds(1, 101, (select id from t where k = 'i'), 1, 41), 'ERR DKQ01', 'nor the seller');
select is(pg_temp.adds(5, 103, (select id from t where k = 'i'), 1, 41), 'ERR DKQ01', 'nor a third business');
select is(pg_temp.adds(2, 102, (select id from t where k = 'i'), 2, 41), 'ERR DKQ20 stale', 'another version than the one read is refused');
select is(pg_temp.adds(2, 102, (select id from t where k = 'i'), 1, 49), 'ERR DKQ01', 'a line it does not have is not found');
select is(pg_temp.adds(2, 102, (select id from t where k = 'i'), 1, 43), 'ERR DKQ21 service', 'a service needs no item');
do $do$ begin perform pg_temp.flag(102, 'interWorkspaceOrders', false); end $do$;
select is(pg_temp.adds(2, 102, (select id from t where k = 'i'), 1, 41), 'ERR DKG01 {"feature": "interWorkspaceOrders"}', 'with the switch off nothing is added');
do $do$ begin perform pg_temp.flag(102, 'interWorkspaceOrders', true); end $do$;
select is(pg_temp.items(), (select before from items), 'and none of it left an item');

create temp table added as select pg_temp.adds(2, 102, (select id from t where k = 'i'), 1, 41, false, pg_temp.u(901))::jsonb as j;
select is((select j - 'id' - 'item_id' from added), '{"version": 1, "created": true, "order_line": "none", "next_order": "mapped"}', 'a line becomes an item of the buyer');
select is((select concat_ws('/', s.name, s.inventory_unit, s.stockable, s.purchasable, s.sellable, s.price_cents, m.article_ref, m.net_price_cents, m.price_currency, m.active)
  from public.services s join public.supplier_item_mappings m on m.item_id = s.id and m.supplier_id = pg_temp.u(401) where s.id = (select (j ->> 'item_id')::uuid from added)),
  'Oak desk/piece/t/t/f/0/OAK-1/30000/EUR/t', 'with its name and unit, the article code and net price at the supplier, and not for sale without a price of its own');
select is(pg_temp.adds(2, 102, (select id from t where k = 'i'), 1, 41, false, pg_temp.u(901))::jsonb - 'created', (select j - 'created' from added), 'sent twice after a lost answer: the same item');
select is(pg_temp.adds(2, 102, (select id from t where k = 'i'), 1, 41)::jsonb, (select j || '{"created": false}' from added), 'asked again by another request: the item that is there');
select is(pg_temp.adds(2, 102, (select id from t where k = 'i'), 1, 44)::jsonb ->> 'next_order', 'unmapped', 'a line without an article code makes an item that the next order does not find by itself');
select is(pg_temp.adds(2, 102, (select id from t where k = 'i'), 1, 44)::jsonb ->> 'created', 'false', 'yet twice makes one here too');
do $do$ begin perform pg_temp.adds(2, 102, (select id from t where k = 'i'), 1, 42); end $do$;
select is((select inventory_unit from public.services where id = pg_temp.item('Shelf · crate')), 'piece', 'a unit the buyer does not know stands in the name');
select is(pg_temp.items() - (select before from items), 3, 'three lines made three items');
select is((select count(*)::int from public.supplier_item_mappings where workspace_id = pg_temp.u(102)), 1, 'and the one with a code an article of the supplier');
select is(pg_temp.lines_of(2, (select id from t where k = 'i')), 'mapped mapped service mapped service', 'the lines read as found');
do $do$ begin perform pg_temp.accept(2, 102, (select id from t where k = 'i'), 1); end $do$;
select is((select string_agg(coalesce(s.name, '-'), ', ' order by l.line_no) from public.purchase_order_lines l left join public.services s on s.id = l.service_id
  where l.order_id = (pg_temp.row_of((select id from t where k = 'i'))).purchase_order_id), 'Oak desk, Shelf · crate, -, Lamp, -', 'and the order made of them names the items');

-- the next order finds the article by its code; the order of a quote stands as sent
insert into t values ('n', pg_temp.offered(jsonb_build_array(pg_temp.line(51, 'Oak desk', '1', '310', 'piece', jsonb_build_object('supply', 'goods', 'item_id', pg_temp.u(801))),
  pg_temp.line(44, 'Lamp', '1', '20'), pg_temp.line(53, 'Steel desk', '1', '200', 'piece', jsonb_build_object('supply', 'goods', 'item_id', pg_temp.u(802))))));
select is(pg_temp.lines_of(2, (select id from t where k = 'n')), 'mapped unmapped unmapped', 'the next order finds the item by the article code alone');
do $do$ begin perform pg_temp.accept(2, 102, (select id from t where k = 'n'), 1); end $do$;
select is(pg_temp.adds(2, 102, (select id from t where k = 'n'), 1, 53)::jsonb - 'id' - 'item_id', '{"version": 1, "created": true, "order_line": "as_sent", "next_order": "mapped"}',
  'added after the quote was accepted, the item serves the next order');
select is((select concat_ws('/', o.state, o.revision, l.service_id is null) from public.purchase_orders o join public.purchase_order_lines l on l.order_id = o.id and l.line_no = 3
  where o.id = (pg_temp.row_of((select id from t where k = 'n'))).purchase_order_id), 'sent/2/t', 'and the order stands as it was sent');

-- a draft takes the item
insert into t select 'v', (pg_temp.as_user(1, format('select public.save_customer_order_draft_v1(%L, null, null, %L, %L, %L, '''', '''', %L)::text', pg_temp.u(101), pg_temp.u(301),
  pg_temp.today(), pg_temp.today() + 9, jsonb_build_array(pg_temp.line(61, 'Bench', '2', '80'), pg_temp.line(62, 'Rack', '1', '30'))))::jsonb ->> 'order_id')::uuid;
do $do$ begin perform pg_temp.as_user(1, format('select public.confirm_customer_order_v1(%L, %L, 1, 1)::text', pg_temp.u(101), (select id from t where k = 'v')));
  perform pg_temp.propose(1, 101, 'sales_order', (select id from t where k = 'v'), 1); perform pg_temp.accept(2, 102, (select id from t where k = 'v'), 1); end $do$;
create or replace function pg_temp.draft() returns text language sql as $f$
  select concat_ws('/', o.state, o.revision, string_agg(concat_ws(' ', l.line_no, l.description, trim_scale(l.quantity), l.unit, l.unit_price_cents, l.service_id is not null), ', ' order by l.line_no))
    from public.purchase_orders o join public.purchase_order_lines l on l.order_id = o.id where o.id = (pg_temp.row_of((select id from t where k = 'v'))).purchase_order_id group by o.id
$f$;
select is(pg_temp.adds(2, 102, (select id from t where k = 'v'), 1, 61)::jsonb ->> 'order_line', 'named', 'the draft of the buyer takes the item');
select is(pg_temp.draft(), 'draft/2/1 Bench 2 piece 8000 t, 2 Rack 1 piece 3000 f', 'on its own line, and is a revision newer');
select is(pg_temp.adds(2, 102, (select id from t where k = 'v'), 1, 61)::jsonb ->> 'order_line', 'named', 'asked again it says the same');
select is(pg_temp.draft(), 'draft/2/1 Bench 2 piece 8000 t, 2 Rack 1 piece 3000 f', 'and changes nothing');
do $do$ begin update public.purchase_order_lines set description = 'Another rack' where description = 'Rack' and workspace_id = pg_temp.u(102); end $do$;
select is(pg_temp.adds(2, 102, (select id from t where k = 'v'), 1, 62)::jsonb ->> 'order_line', 'changed', 'a line the buyer wrote anew is left as it is');

-- what the line names decides, not its id alone; what was sent back or ended takes no item
insert into t values ('y', pg_temp.offered(jsonb_build_array(pg_temp.line(71, 'Mat', '1', '15'))));
do $do$ begin perform pg_temp.adds(2, 102, (select id from t where k = 'y'), 1, 71);
  perform pg_temp.quote(jsonb_build_array(pg_temp.line(71, 'Mat', '2', '14')), (select id from t where k = 'y')); perform pg_temp.propose(1, 101, 'quote', (select id from t where k = 'y'), 2); end $do$;
select is(pg_temp.lines_of(2, (select id from t where k = 'y')), 'mapped', 'another price or quantity in a revision keeps the item');
do $do$ begin perform pg_temp.quote(jsonb_build_array(pg_temp.line(71, 'Curtain', '2', '14')), (select id from t where k = 'y')); perform pg_temp.propose(1, 101, 'quote', (select id from t where k = 'y'), 3); end $do$;
select is(pg_temp.lines_of(2, (select id from t where k = 'y')), 'unmapped', 'another thing on the same line does not');
do $do$ begin perform pg_temp.refuse(2, 102, (select id from t where k = 'y'), 3, 'No'); end $do$;
select is(pg_temp.adds(2, 102, (select id from t where k = 'y'), 3, 71), 'ERR DKQ20 answered', 'nothing is added from what was sent back');

-- ── the seller finds its item by its own code, then by the customer's ──
insert into public.customer_item_codes (workspace_id, customer_id, item_id, code, kind) values
  (pg_temp.u(101), pg_temp.u(301), pg_temp.u(802), 'C-7', 'reference'), (pg_temp.u(101), pg_temp.u(301), pg_temp.u(804), 'OAK-1', 'reference'),
  (pg_temp.u(101), pg_temp.u(301), pg_temp.u(802), '4006381333931', 'barcode'), (pg_temp.u(101), pg_temp.u(301), pg_temp.u(804), 'AB12', 'rfid'),
  (pg_temp.u(101), pg_temp.u(301), pg_temp.u(802), 'C-8', 'reference'), (pg_temp.u(101), pg_temp.u(301), pg_temp.u(804), 'C-8', 'barcode');
create or replace function pg_temp.sells(p_code text) returns text language sql as $f$
  select coalesce((select s.name from public.interworkspace_seller_item(pg_temp.u(101), pg_temp.u(301), p_code) f join public.services s on s.id = f.item_id), 'none')
$f$;
do $do$ begin perform pg_temp.flag(101, 'customerItemCodes', true); end $do$;
select is(pg_temp.sells('PINE-1'), 'Pine desk', 'a code of the seller finds its item');
select is(pg_temp.sells('C-7') || ', ' || pg_temp.sells('4006381333931'), 'Steel desk, Steel desk', 'so does the reference or the barcode of the customer');
select is(pg_temp.sells('OAK-1'), 'Oak desk', 'where both have the code, the seller''s own comes first');
select is(pg_temp.sells('AB12') || ', ' || pg_temp.sells('C-8'), 'none, none', 'a tag is no article code, and one code for two articles finds neither');
insert into public.supplier_item_mappings (workspace_id, supplier_id, item_id, article_ref) select pg_temp.u(102), pg_temp.u(401), pg_temp.item('Lamp'), 'C-7';
insert into t values ('z', pg_temp.purchase(jsonb_build_array(jsonb_build_object('service_id', pg_temp.item('Lamp'), 'description', 'Desk', 'quantity', '1', 'unit', 'piece', 'unit_price_cents', 900)), 704));
do $do$ begin perform pg_temp.propose(2, 102, 'purchase_order', (select id from t where k = 'z'), 2); end $do$;
select is(pg_temp.reads(1, 101, (select id from t where k = 'z')) #>> '{lines,0,item}', 'mapped', 'a purchase order with the code of the customer reads as found');
do $do$ begin perform pg_temp.accept(1, 101, (select id from t where k = 'z'), 1); end $do$;
select is((select r.lines #>> '{0,item_id}' from public.customer_order_revisions r where r.order_id = (pg_temp.row_of((select id from t where k = 'z'))).sales_order_id), pg_temp.u(802)::text,
  'and the draft of the seller names its own item');
do $do$ begin perform pg_temp.flag(101, 'customerItemCodes', false); end $do$;
select is(pg_temp.sells('C-7'), 'none', 'with the codes of customers off only its own count');

do $do$ begin perform pg_temp.as_user(1, format('select public.revoke_party_link_v1(%L)::text', pg_temp.u(622))); end $do$;
select is(pg_temp.adds(2, 102, (select id from t where k = 'n'), 1, 44), 'ERR DKQ18 no_link', 'once the link has ended nothing is added');

select is(pg_temp.books(), (select before from money), 'no bill, invoice, posting, request or received invoice came of any of it');

select * from finish();
rollback;
