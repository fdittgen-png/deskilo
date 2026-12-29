-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What two businesses of one server still have open stops the copy of the one that moves, and is named with the numbers of both; what
-- they finished does not. The one that stays reads its finished orders the same before the other left, after it and after it came back.
-- That the copy arrives whole is shown on two databases by scripts/business_move_in_check.sh. Rolled back.
begin;
select no_plan();

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8508-%s', lpad((n + 509400000)::text, 12, '0'))::uuid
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
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'stays-' || n || '@deskilo.test', '',
       now(), now(), now() from generate_series(1, 6) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, vat_id, legal_id, street, city, postal_code, address,
                               role_permissions, feature_flags)
select pg_temp.u(w), t, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(o), 'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
       '4 avenue de Castelnau, 34120 Pézenas', '{"admin": ["issueInvoices"], "member": []}',
       '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "customerQuotes": true, "salesOrders": true, "purchases": true,
         "supplyExpenses": true, "purchaseOrders": true, "stockManagement": true, "interWorkspaceOrders": true, "goodsDelivery": true, "stockReturns": true, "invoiceCreditNotes": true}'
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
insert into public.party_links (id, workspace_id, subject_kind, supplier_id, target_workspace_id, state, request_id, requested_by, decided_at) values
  (pg_temp.u(502), pg_temp.u(102), 'supplier', pg_temp.u(401), pg_temp.u(101), 'confirmed', pg_temp.u(592), pg_temp.u(202), now());
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from) values
  (pg_temp.u(312), pg_temp.u(102), 'Reduced 10 %', 10, 'S', true, true, '2000-01-01') on conflict do nothing;
create temp table t (k text primary key, id uuid);

-- the row, the seller's and the buyer's document of the order called k
create or replace function pg_temp.row_of(p_k text) returns public.interworkspace_orders language sql as $f$
  select o from public.interworkspace_orders o where o.id = (select id from t where k = p_k)
$f$;
create or replace function pg_temp.must(p text) returns jsonb language plpgsql as $f$
begin if p like 'ERR%' then raise exception 'setup: %', p; end if; return p::jsonb; end $f$;
-- confirms the open draft of the seller's order
create or replace function pg_temp.confirm(p_k text) returns text language sql as $f$
  select pg_temp.as_user(1, format('select public.confirm_customer_order_v1(%L, %L, %s, %s)::text', pg_temp.u(101), r.order_id, r.revision, r.draft_version))
    from public.customer_order_revisions r where r.order_id = (pg_temp.row_of(p_k)).sales_order_id and r.status = 'draft'
$f$;
-- a quote of these lines, accepted by the buyer and turned into the seller's confirmed order
create or replace function pg_temp.joined(p_k text, p_lines jsonb, p_confirm boolean default true, p_order boolean default true) returns void language plpgsql as $f$
declare q uuid; o uuid;
begin
  q := (pg_temp.must(pg_temp.as_user(1, format('select public.save_customer_quote_draft_v1(%L, null, null, %L, %L, %L, '''', '''', '''', %L)::text', pg_temp.u(101),
    pg_temp.u(301), pg_temp.today(), pg_temp.today() + 30, p_lines))) ->> 'quote_id')::uuid;
  perform pg_temp.must(pg_temp.as_user(1, format('select public.send_customer_quote_v1(%L, %L, 1, %s)::text', pg_temp.u(101), q,
    (select r.draft_version from public.customer_quote_revisions r where r.quote_id = q))));
  o := (pg_temp.must(pg_temp.as_user(1, format('select public.propose_counterpart_v1(%L, ''quote'', %L, %L, 1, gen_random_uuid())::text', pg_temp.u(101), q, pg_temp.u(102)))) ->> 'id')::uuid;
  insert into t values (p_k, o);
  perform pg_temp.must(pg_temp.as_user(2, format('select public.accept_counterpart_v1(%L, %L, 1, gen_random_uuid())::text', pg_temp.u(102), o)));
  if p_order then
    perform pg_temp.must(pg_temp.as_user(1, format('select public.create_order_from_quote_v1(%L, %L)::text', pg_temp.u(101), q)));
    if p_confirm then perform pg_temp.must(pg_temp.confirm(p_k)); end if;
  end if;
end $f$;

insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(421), pg_temp.u(101), 'Desk', 10000, true, 'piece', 'none', true);
do $do$ begin perform pg_temp.must(pg_temp.as_user(1, format('select public.stock_move_v1(%L, gen_random_uuid(), %L::jsonb, ''receipt'')::text', pg_temp.u(101),
  jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(421), 'quantity', '900', 'to', (select l.id from public.stock_locations l where l.workspace_id = pg_temp.u(101) and l.code = 'MAIN'),
     'from', (select l.id from public.stock_locations l where l.workspace_id = pg_temp.u(101) and l.kind = 'supplier' order by l.created_datetime limit 1)))))); end $do$;
-- an order of this many desks, confirmed by the seller and sent by the buyer
create or replace function pg_temp.ordered(p_k text, p_qty text) returns void language sql as $f$
  select pg_temp.joined(p_k, jsonb_build_array(pg_temp.line(11, 'Desk', p_qty, '100', 'piece', jsonb_build_object('supply', 'goods', 'item_id', pg_temp.u(421)))));
  select pg_temp.must(pg_temp.as_user(2, format('select public.mark_purchase_order_sent_v1(%L, %L, %s, gen_random_uuid())::text', pg_temp.u(102), o.id, o.revision)))
    from public.purchase_orders o where o.id = (pg_temp.row_of(p_k)).purchase_order_id and o.state = 'draft'
$f$;
-- the seller ships a parcel of this many
create or replace function pg_temp.ships(p_k text, p_qty text) returns void language plpgsql as $f$
begin
  perform pg_temp.must(pg_temp.as_user(1, format('select public.deliver_goods_v1(%L, ''order'', %L, %L, gen_random_uuid())::text', pg_temp.u(101), (pg_temp.row_of(p_k)).sales_order_id,
    jsonb_build_array(jsonb_build_object('line_id', pg_temp.u(11), 'quantity', p_qty)))));
  -- parcels of one transaction share a moment: each gets one of its own, in the order they left
  update public.goods_deliveries d set delivered_at = now() - interval '1 hour' + n.i * interval '1 minute'
    from (select x.delivery_id, x.number as i from public.interworkspace_deliveries x where x.order_id = (select id from t where k = p_k)) n where n.delivery_id = d.id;
end $f$;
-- the buyer books what it accepts and what it refuses
create or replace function pg_temp.books(p_k text, p_accepted text, p_refused text default '0') returns void language plpgsql as $f$
begin
  perform pg_temp.must(pg_temp.as_user(2, (select format('select public.record_purchase_order_receipt_v1(%L, %L, %s, %L, %L, '''', gen_random_uuid())::text', pg_temp.u(102), o.id, o.revision, pg_temp.today(),
      jsonb_build_array(jsonb_build_object('line_no', 1, 'quantity', p_accepted, 'rejected_quantity', p_refused, 'rejection_reason', case when p_refused <> '0' then 'Scratched' else '' end)))
    from public.purchase_orders o where o.id = (pg_temp.row_of(p_k)).purchase_order_id)));
end $f$;

create or replace function pg_temp.open_of(n int) returns text[] language sql as $f$
  select coalesce(array_agg(x order by o), '{}') from public.business_move_unfinished(array[pg_temp.u(n)]) with ordinality y(x, o)
$f$;
-- the numbers of the seller's order, its quote and the buyer's order
create or replace function pg_temp.numbers(p_k text) returns text[] language sql as $f$
  select array[(select s.reference from public.customer_orders s where s.id = (pg_temp.row_of(p_k)).sales_order_id),
               (select q.reference from public.customer_quotes q where q.id = (pg_temp.row_of(p_k)).quote_id),
               (select p.reference from public.purchase_orders p where p.id = (pg_temp.row_of(p_k)).purchase_order_id)]
$f$;
-- a word for the link line of business n
create or replace function pg_temp.link_with(n int) returns text language sql as $f$
  select 'the link with the business ' || pg_temp.u(n) || ' is still open: one of the two ends it'
$f$;

select is(pg_temp.open_of(103), '{}'::text[], 'a business that never dealt with another has nothing open');
select is(pg_temp.open_of(101), array[pg_temp.link_with(102)], 'a link that stands stops the seller, and both links of the two are one line');
select is(pg_temp.open_of(102), array[pg_temp.link_with(101)], 'and the buyer');

-- a proposal nobody answered
do $do$
declare q uuid;
begin
  q := (pg_temp.must(pg_temp.as_user(1, format('select public.save_customer_quote_draft_v1(%L, null, null, %L, %L, %L, '''', '''', '''', %L)::text', pg_temp.u(101), pg_temp.u(301),
    pg_temp.today(), pg_temp.today() + 30, jsonb_build_array(pg_temp.line(11, 'Desk', '2', '100'))))) ->> 'quote_id')::uuid;
  perform pg_temp.must(pg_temp.as_user(1, format('select public.send_customer_quote_v1(%L, %L, 1, %s)::text', pg_temp.u(101), q,
    (select r.draft_version from public.customer_quote_revisions r where r.quote_id = q))));
  insert into t values ('asked', (pg_temp.must(pg_temp.as_user(1, format('select public.propose_counterpart_v1(%L, ''quote'', %L, %L, 1, gen_random_uuid())::text',
    pg_temp.u(101), q, pg_temp.u(102)))) ->> 'id')::uuid);
end $do$;
select is((pg_temp.open_of(101))[1], format('an order is proposed and not answered: quote %s of this business, no purchase order yet of the business %s', (pg_temp.numbers('asked'))[2], pg_temp.u(102)),
          'a proposal is named to the seller');
do $do$ begin perform pg_temp.must(pg_temp.as_user(2, format('select public.refuse_counterpart_v1(%L, %L, 1, ''Too dear'', gen_random_uuid())::text', pg_temp.u(102), (select id from t where k = 'asked')))); end $do$;
select is(pg_temp.open_of(101), array[pg_temp.link_with(102)], 'once refused it is finished');

-- an order both have, then a parcel on its way
do $do$ begin perform pg_temp.ordered('a', '10'); end $do$;
select is(pg_temp.open_of(101), array[format('an order is not finished: sales order %s of this business, purchase order %s of the business %s',
          (pg_temp.numbers('a'))[1], (pg_temp.numbers('a'))[3], pg_temp.u(102)), pg_temp.link_with(102)], 'an open order is named with both numbers');
select is((pg_temp.open_of(102))[1], format('an order is not finished: sales order %s of the business %s, purchase order %s of this business',
          (pg_temp.numbers('a'))[1], pg_temp.u(101), (pg_temp.numbers('a'))[3]), 'and to the buyer the same way');
do $do$ begin perform pg_temp.ships('a', '10'); end $do$;
select is((pg_temp.open_of(102))[2], format('goods are on their way and not booked in: sales order %s of the business %s, purchase order %s of this business',
          (pg_temp.numbers('a'))[1], pg_temp.u(101), (pg_temp.numbers('a'))[3]), 'a parcel on its way is named as well');
select is((select count(*)::int from unnest(pg_temp.open_of(101) || pg_temp.open_of(102)) x where x ~ '(Seller|Buyer|Desk|Too dear)'), 0, 'no name, text or reason of anybody is in it');
do $do$ begin perform pg_temp.books('a', '10'); end $do$;
select is(cardinality(pg_temp.open_of(102)), 2, 'booked in: nothing is on its way, and the seller''s order is still to be invoiced');
set local session_replication_role = replica;
update public.customer_orders set status = 'invoiced' where id = (pg_temp.row_of('a')).sales_order_id;
set local session_replication_role = origin;
select is(pg_temp.open_of(102), array[pg_temp.link_with(101)], 'received and invoiced: a finished order does not stop, even while the link stands');

-- the link ends: an order without goods on the way goes on at each of the two alone, one with goods waits for them
do $do$ begin perform pg_temp.ordered('b', '10'); perform pg_temp.ordered('c', '10'); perform pg_temp.ships('c', '4'); end $do$;
select is(cardinality(pg_temp.open_of(101)), 4, 'two open orders, goods and the link');
do $do$ begin
  perform pg_temp.must(pg_temp.as_user(1, format('select public.revoke_billing_party_link_v1(%L)::text', pg_temp.u(501))));
  perform pg_temp.must(pg_temp.as_user(2, format('select public.revoke_party_link_v1(%L)::text', pg_temp.u(502))));
end $do$;
create temp table keep (name text primary key, v text);
select is(pg_temp.open_of(101), array[format('goods are on their way and not booked in: sales order %s of this business, purchase order %s of the business %s',
          (pg_temp.numbers('c'))[1], (pg_temp.numbers('c'))[3], pg_temp.u(102))], 'the link ended: only goods on their way still stop');
do $do$ begin perform pg_temp.books('c', '4'); end $do$;
select is(pg_temp.open_of(101) || pg_temp.open_of(102), '{}'::text[], 'booked in: nothing stops either of the two');
select is((select count(*)::int from public.interworkspace_orders o where o.workspace_id = pg_temp.u(101)), 4, 'and every order of the two is still there');

-- what the buyer reads, as text: its linked orders and its own purchase orders
create or replace function pg_temp.reads() returns text language sql as $f$
  select (pg_temp.as_user(2, format('select public.counterparts_v1(%L)::text', pg_temp.u(102))) || pg_temp.as_user(2,
    format('select string_agg(p::text || (select string_agg(l::text, '','' order by l.id) from public.purchase_order_lines l where l.order_id = p.id), '';'' order by p.id) from public.purchase_orders p where p.workspace_id = %L', pg_temp.u(102))))
$f$;
insert into keep values ('before', pg_temp.reads());
select ok((select v not like '%ERR %' and length(v) > 1000 from keep where name = 'before'), 'the buyer may read both');
select is((select count(*)::int from jsonb_array_elements(pg_temp.as_user(2, format('select public.counterparts_v1(%L)::text', pg_temp.u(102)))::jsonb) e where e ->> 'state' = 'ended'), 3,
          'the buyer reads the three accepted orders as ended');

-- the seller leaves this server
insert into public.platform_admins (user_id) values (pg_temp.u(6));
set local session_replication_role = replica;
delete from public.push_config;
insert into public.push_config (id, functions_url, anon_key) values (true, 'https://old.example/functions/v1', 'anon');
set local session_replication_role = origin;
insert into keep values ('pass', pg_temp.as_user(6, 'select public.operator_move_pass_v1() ->> ''pass'''));
insert into keep values ('agreed', pg_temp.as_user(1, format('select public.business_move_agree_v1(%L, %L) ->> ''address''', pg_temp.u(101),
  jsonb_build_object('format', 1, 'place', pg_temp.u(70), 'business', pg_temp.u(101), 'server', pg_temp.u(80), 'address', 'https://new.example', 'key', 'publishable',
    'name', 'New house', 'country', 'DE', 'hand_back', public.business_move_print('the way back')))));
insert into keep values ('rests', pg_temp.as_user(6, format('select public.operator_rest_business_v1(%L, ''moving_away'') ->> ''reason''', pg_temp.u(101))));
update public.businesses_at_rest set rested_at = now() - interval '121 minutes';
insert into keep values ('last', public.business_move_last_copy((select v from keep where name = 'pass'), pg_temp.u(101), pg_temp.u(70)) ->> 'release');
do $do$ begin perform public.business_move_copied(pg_temp.u(101), pg_temp.u(70), (select v from keep where name = 'last'), repeat('a', 64), 12, 3); end $do$;
select is(public.business_move_let_go((select v from keep where name = 'pass'), jsonb_build_object('format', 1, 'business', pg_temp.u(101), 'place', pg_temp.u(70), 'server', pg_temp.u(80),
  'copy', repeat('a', 64), 'release', (select v from keep where name = 'last'), 'rows', 12, 'files', 3)) ->> 'again', 'false', 'this server lets the seller go');
select is(pg_temp.reads(), (select v from keep where name = 'before'), 'the buyer reads the same after the seller left');
savepoint left_behind;
do $do$ begin perform pg_temp.books('b', '10'); end $do$;
select is((select p.state from public.purchase_orders p where p.id = (pg_temp.row_of('b')).purchase_order_id), 'received', 'and goes on with an order of its own that the two once shared');
rollback to savepoint left_behind;
select is(public.business_move_wake((select v from keep where name = 'pass'), pg_temp.u(101), pg_temp.u(70), 'the way back') ->> 'again', 'false', 'the seller comes back with the code of the hand-back');
select is(pg_temp.reads(), (select v from keep where name = 'before'), 'and the buyer still reads the same');

select throws_ok($$set local role authenticated; select * from public.business_move_unfinished('{}')$$, '42501', null, 'nobody who signs in asks this');
reset role;

select * from finish();
rollback;
