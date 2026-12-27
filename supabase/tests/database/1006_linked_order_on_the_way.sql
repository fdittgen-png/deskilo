-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What is on its way to the buyer of an order two linked businesses share counts each piece once: what was accepted, what was
-- refused, what went back. Rolled back.
begin;
select plan(11);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8051-%s', lpad((n + 509400000)::text, 12, '0'))::uuid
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
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'onway-' || n || '@deskilo.test', '',
       now(), now(), now() from generate_series(1, 5) n;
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
-- the seller takes back this many of the parcel with this number
create or replace function pg_temp.back(p_k text, p_parcel int, p_qty text) returns void language plpgsql as $f$
begin
  perform pg_temp.must(pg_temp.as_user(1, (select format('select public.stock_return_v1(%L, gen_random_uuid(), gen_random_uuid(), ''correction'', %L)::text', pg_temp.u(101),
      jsonb_build_array(jsonb_build_object('return_line_id', gen_random_uuid(), 'source_movement_id', gm.movement_id, 'quantity', p_qty)))
    from public.interworkspace_deliveries x join public.goods_delivery_lines l on l.delivery_id = x.delivery_id join public.goods_delivery_movements gm on gm.delivery_line_id = l.id
   where x.order_id = (select id from t where k = p_k) and x.number = p_parcel)));
end $f$;
-- what the buyer reads of its line: shipped / on the way / proposed for a receipt
create or replace function pg_temp.way(p_k text) returns text language sql as $f$
  select concat_ws('/', l ->> 'shipped', l ->> 'on_the_way', l ->> 'proposed') from (
    select e #> '{shipment,lines,0}' as l from jsonb_array_elements(pg_temp.must(pg_temp.as_user(2, format('select public.counterparts_v1(%L)::text', pg_temp.u(102))))) e
     where e ->> 'id' = (select id::text from t where k = p_k)) x
$f$;

do $do$ begin perform pg_temp.ordered('a', '20'); perform pg_temp.ships('a', '10'); perform pg_temp.books('a', '8', '2'); perform pg_temp.back('a', 1, '2'); end $do$;
select is(pg_temp.way('a'), '8/0/0', 'refused and taken back: nothing is on the way');
do $do$ begin perform pg_temp.ships('a', '10'); end $do$;
select is(pg_temp.way('a'), '18/10/10', 'refused, taken back and sent again: 10 on the way');
do $do$ begin perform pg_temp.ordered('b', '10'); perform pg_temp.ships('b', '10'); perform pg_temp.back('b', 1, '10'); end $do$;
select is(pg_temp.way('b'), '0/0/0', 'a parcel called back before the buyer booked it is not on the way');
do $do$ begin perform pg_temp.ordered('c', '20'); perform pg_temp.ships('c', '10'); perform pg_temp.books('c', '10'); perform pg_temp.back('c', 1, '3'); end $do$;
select is(pg_temp.way('c'), '7/0/0', 'accepted goods returned later are not on the way');
do $do$ begin perform pg_temp.ordered('d', '20'); perform pg_temp.ships('d', '10'); perform pg_temp.books('d', '8', '2'); perform pg_temp.ships('d', '10'); end $do$;
select is(pg_temp.way('d'), '20/10/10', 'refused goods that are still at the buyer are off once');
do $do$ begin perform pg_temp.back('d', 2, '10'); end $do$;
select is(pg_temp.way('d'), '10/0/0', 'and the next parcel called back leaves nothing on the way');
do $do$ begin perform pg_temp.ordered('e', '20'); perform pg_temp.ships('e', '10'); perform pg_temp.books('e', '0', '10'); perform pg_temp.back('e', 1, '10'); perform pg_temp.ships('e', '10'); end $do$;
select is(pg_temp.way('e'), '10/10/10', 'a parcel refused and taken back whole is off once');
do $do$ begin perform pg_temp.ordered('f', '20'); perform pg_temp.ships('f', '10'); perform pg_temp.back('f', 1, '10'); perform pg_temp.ships('f', '10'); perform pg_temp.books('f', '8', '2'); end $do$;
select is(pg_temp.way('f'), '10/0/0', 'a parcel called back is not the goods refused in the next one');
do $do$ begin perform pg_temp.ordered('g', '30'); perform pg_temp.ships('g', '10'); perform pg_temp.books('g', '10'); perform pg_temp.ships('g', '10'); perform pg_temp.books('g', '8', '2'); perform pg_temp.back('g', 2, '2'); perform pg_temp.ships('g', '10'); end $do$;
select is(pg_temp.way('g'), '28/10/10', 'goods refused in the second of three parcels are off once');
do $do$ begin perform pg_temp.ordered('h', '5'); perform pg_temp.ships('h', '3'); perform pg_temp.books('h', '5'); end $do$;
select is(pg_temp.way('h'), '3/0/0', 'five received of three announced stays zero');
do $do$ begin perform pg_temp.ordered('j', '10'); perform pg_temp.ships('j', '10'); perform pg_temp.back('j', 1, '2'); end $do$;
select is(pg_temp.way('j'), '8/8/8', 'goods taken back before the booking are off, the rest is on the way');

select * from finish();
rollback;
