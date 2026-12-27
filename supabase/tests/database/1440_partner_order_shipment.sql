-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What the seller ships of an order two linked businesses share, told to the buyer: the day it ships, what left, the carrier and what
-- came back. Nothing of it is answered, nothing is a receipt, and the seller's command goes through whatever the buyer's order is.
-- Sessions of the seller, the buyer, a person of the buyer without the right to purchase and a third business. Rolled back.
begin;
select plan(72);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8039-%s', lpad((n + 509400000)::text, 12, '0'))::uuid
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
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'partner-' || n || '@deskilo.test', '',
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
-- the seller opens a revision, sets fields of one line in the draft (null drops the line), and confirms it
create or replace function pg_temp.sets(p_k text, p_line int, p_fields jsonb) returns text language plpgsql as $f$
declare s uuid := (pg_temp.row_of(p_k)).sales_order_id; r public.customer_order_revisions; a text;
begin
  if not exists (select 1 from public.customer_order_revisions where order_id = s and status = 'draft') then
    perform pg_temp.must(pg_temp.as_user(1, format('select public.amend_customer_order_v1(%L, %L)::text', pg_temp.u(101), s)));
  end if;
  select * into r from public.customer_order_revisions where order_id = s and status = 'draft';
  a := pg_temp.as_user(1, format('select public.save_customer_order_draft_v1(%L, %L, %s, %L, %L, %L, '''', '''', %L)::text', pg_temp.u(101), s, r.draft_version, pg_temp.u(301), r.ordered_on, r.requested_on,
    (select jsonb_agg(case when e ->> 'line_id' = pg_temp.u(p_line)::text then e || p_fields else e end order by i) from jsonb_array_elements(r.lines) with ordinality x(e, i)
      where p_fields is not null or e ->> 'line_id' <> pg_temp.u(p_line)::text)));
  if a like 'ERR%' then return a; end if;
  return pg_temp.confirm(p_k);
end $f$;
-- what a side reads of the order
create or replace function pg_temp.reads(n int, p_ws int, p_k text, p_client boolean default false) returns jsonb language sql as $f$
  select e from jsonb_array_elements(pg_temp.must(pg_temp.as_user(n, format('select public.counterparts_v1(%L)::text', pg_temp.u(p_ws)), p_client))) e where e ->> 'id' = (select id::text from t where k = p_k)
$f$;
-- how the two stand, read by the seller, by the buyer and kept on the row
create or replace function pg_temp.stands(p_k text) returns text language sql as $f$
  select case when a = b and a = c then a else a || ' | ' || b || ' | ' || c end from (select concat_ws(' ', s ->> 'sync_state', s ->> 'sync_reason') as a, concat_ws(' ', y ->> 'sync_state', y ->> 'sync_reason') as b,
    concat_ws(' ', (pg_temp.row_of(p_k)).sync_state, nullif((pg_temp.row_of(p_k)).sync_reason, '')) as c from (select pg_temp.reads(1, 101, p_k) as s, pg_temp.reads(2, 102, p_k) as y) r) q
$f$;
-- the purchase order: its state, revision, day, and each line with its number, quantity, unit price and what arrived
create or replace function pg_temp.bought(p_k text) returns text language sql as $f$
  select concat_ws(' ', o.state, o.revision, o.expected_on - pg_temp.today()) || ': ' || string_agg(concat_ws(' ', l.line_no, l.description, trim_scale(l.quantity), l.unit_price_cents,
    nullif(trim_scale(l.received_quantity), 0)), ', ' order by l.line_no)
    from public.purchase_orders o join public.purchase_order_lines l on l.order_id = o.id where o.id = (pg_temp.row_of(p_k)).purchase_order_id group by o.id
$f$;
-- the changes of the order, in the order they were made
create or replace function pg_temp.said(p_k text) returns text language sql as $f$
  select coalesce(string_agg(concat_ws(' ', c.side, c.number, c.kind, c.state, nullif(c.refusal, '')), ', ' order by c.made_at, c.side), 'nothing') from public.interworkspace_changes c where c.order_id = (select id from t where k = p_k)
$f$;
create or replace function pg_temp.change(p_k text, p_side text, p_number int default null) returns public.interworkspace_changes language sql as $f$
  select c from public.interworkspace_changes c where c.order_id = (select id from t where k = p_k) and c.side = p_side and (p_number is null and c.state = 'pending' or c.number = p_number)
$f$;
-- user n of p_ws accepts, or with a reason refuses, the change of a side: the one that waits, or this number of it
create or replace function pg_temp.answer(n int, p_ws int, p_k text, p_side text, p_reason text default null, p_number int default null, p_request uuid default gen_random_uuid(), p_client boolean default false)
returns text language sql as $f$
  select pg_temp.as_user(n, case when p_reason is null then format('select public.accept_counterpart_change_v1(%L, %L, %s, %L)::text', pg_temp.u(p_ws), c.id, c.number, p_request)
    else format('select public.refuse_counterpart_change_v1(%L, %L, %s, %L, %L)::text', pg_temp.u(p_ws), c.id, c.number, p_reason, p_request) end, p_client)
    from (select (pg_temp.change(p_k, p_side, p_number)).*) c
$f$;
-- the buyer receives a quantity of a line; it cancels or closes the rest of its order
create or replace function pg_temp.receive(p_k text, p_no int, p_qty text) returns text language sql as $f$
  select pg_temp.as_user(2, format('select public.record_purchase_order_receipt_v1(%L, %L, %s, %L, %L, '''', gen_random_uuid()) ->> ''state''', pg_temp.u(102), o.id, o.revision, pg_temp.today(),
    jsonb_build_array(jsonb_build_object('line_no', p_no, 'quantity', p_qty)))) from public.purchase_orders o where o.id = (pg_temp.row_of(p_k)).purchase_order_id
$f$;
create or replace function pg_temp.buyer_does(p_k text, p_fn text, p_reason text) returns text language sql as $f$
  select pg_temp.as_user(2, format('select public.%I(%L, %L, %s, %L, gen_random_uuid())::text', p_fn, pg_temp.u(102), o.id, o.revision, p_reason))
    from public.purchase_orders o where o.id = (pg_temp.row_of(p_k)).purchase_order_id
$f$;
create or replace function pg_temp.seller_cancels(p_k text, p_reason text default 'No oak left') returns text language sql as $f$
  select pg_temp.as_user(1, format('select public.cancel_customer_order_v1(%L, %L, %L)::text', pg_temp.u(101), (pg_temp.row_of(p_k)).sales_order_id, p_reason))
$f$;

-- ── what this file adds ─────────────────────────────────────────────────────────────────────────────────
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(421), pg_temp.u(101), 'Desk', 10000, true, 'piece', 'none', true), (pg_temp.u(422), pg_temp.u(101), 'Lamp', 2000, true, 'piece', 'none', true),
  (pg_temp.u(431), pg_temp.u(102), 'Shelf', 3000, true, 'piece', 'none', true);
do $do$ begin perform pg_temp.must(pg_temp.as_user(1, format('select public.stock_move_v1(%L, gen_random_uuid(), %L::jsonb, ''receipt'')::text', pg_temp.u(101),
  (select jsonb_agg(jsonb_build_object('item_id', i, 'quantity', '90', 'to', (select l.id from public.stock_locations l where l.workspace_id = pg_temp.u(101) and l.code = 'MAIN'),
     'from', (select l.id from public.stock_locations l where l.workspace_id = pg_temp.u(101) and l.kind = 'supplier' order by l.created_datetime limit 1)))
     from unnest(array[pg_temp.u(421), pg_temp.u(422)]) i)))); end $do$;
create or replace function pg_temp.desks(p_id int, p_qty text) returns jsonb language sql as $f$
  select pg_temp.line(p_id, 'Desk', p_qty, '100', 'piece', jsonb_build_object('supply', 'goods', 'item_id', pg_temp.u(421))) $f$;
create or replace function pg_temp.lamps(p_id int, p_qty text) returns jsonb language sql as $f$
  select pg_temp.line(p_id, 'Lamp', p_qty, '20', 'piece', jsonb_build_object('supply', 'goods', 'item_id', pg_temp.u(422))) $f$;
create or replace function pg_temp.two() returns jsonb language sql as $f$ select jsonb_build_array(pg_temp.desks(11, '5'), pg_temp.lamps(12, '2')) $f$;
-- the seller says the ship day of the order (days from today, null for none) and of its lines, as {line: day or null}
create or replace function pg_temp.ships(p_k text, p_day int, p_lines jsonb default '{}') returns text language sql as $f$
  select pg_temp.as_user(1, format('select public.set_order_ship_dates_v1(%L, %L, %s, %L, %L) ->> ''ship_dates_version''', pg_temp.u(101), o.id, o.ship_dates_version, pg_temp.today() + p_day,
    (select coalesce(jsonb_agg(jsonb_build_object('line_id', pg_temp.u(key::int), 'date', pg_temp.today() + (value #>> '{}')::int)), '[]') from jsonb_each(p_lines))))
    from public.customer_orders o where o.id = (pg_temp.row_of(p_k)).sales_order_id
$f$;
-- the seller delivers {line: quantity} of the order; the answer names what is left of each line
create or replace function pg_temp.delivers(p_k text, p_lines jsonb, p_request uuid default gen_random_uuid(), p_kind text default 'order') returns text language sql as $f$
  select pg_temp.as_user(1, format('select coalesce((select string_agg(e ->> ''left'', '','' order by e ->> ''line_id'') from jsonb_array_elements(a -> ''lines'') e), a ->> ''replayed'')
      from public.deliver_goods_v1(%L, %L, %L, %L, %L) a', pg_temp.u(101), p_kind, case p_kind when 'quote' then o.quote_id else o.sales_order_id end,
    (select jsonb_agg(jsonb_build_object('line_id', pg_temp.u(key::int), 'quantity', value)) from jsonb_each_text(p_lines)), p_request))
    from (select (pg_temp.row_of(p_k)).*) o
$f$;
-- the seller says who carries the newest delivery of the order
create or replace function pg_temp.tracks(p_k text, p_carrier text, p_code text) returns text language sql as $f$
  select pg_temp.as_user(1, format('select public.set_delivery_tracking_v1(%L, %L, %L, %L) ->> ''tracking_code''', pg_temp.u(101), d.id, p_carrier, p_code))
    from public.goods_deliveries d where d.source_id = (pg_temp.row_of(p_k)).sales_order_id order by d.delivered_at desc, d.id limit 1
$f$;
-- the seller takes back a quantity of the desks of the order's first delivery, as a correction
create or replace function pg_temp.takes_back(p_k text, p_qty text) returns text language sql as $f$
  select left(pg_temp.as_user(1, format('select public.stock_return_v1(%L, gen_random_uuid(), gen_random_uuid(), ''correction'', %L)::text', pg_temp.u(101),
      jsonb_build_array(jsonb_build_object('return_line_id', gen_random_uuid(), 'source_movement_id', m.id, 'quantity', p_qty)))), 1)
    from public.goods_deliveries d join public.goods_delivery_lines l on l.delivery_id = d.id join public.goods_delivery_movements gm on gm.delivery_line_id = l.id
    join public.stock_movements m on m.id = gm.movement_id
   where d.source_id = (pg_temp.row_of(p_k)).sales_order_id and l.line_id = pg_temp.u(11) order by d.delivered_at, d.id limit 1
$f$;
-- a shipment in short: the day of the order; per line shipped/on its way/proposed and its day; per delivery its lines, what came
-- back, who carries it and how many lines were left out
create or replace function pg_temp.short(s jsonb) returns text language sql as $f$
  select case when s is null then 'nothing' else concat_ws(' | ', coalesce(((s ->> 'ships_on')::date - pg_temp.today())::text, '-'),
    (select string_agg(concat_ws(' ', e ->> 'line_no', (e ->> 'shipped') || '/' || (e ->> 'on_the_way') || '/' || (e ->> 'proposed'), '+' || ((e ->> 'ships_on')::date - pg_temp.today())), ', ' order by i)
       from jsonb_array_elements(s -> 'lines') with ordinality x(e, i)),
    (select string_agg(concat_ws(' ', '#' || (d ->> 'number'), case when (d ->> 'delivered_on')::date <> pg_temp.today() then 'another day' end,
        (select string_agg((l ->> 'line_no') || 'x' || (l ->> 'quantity') || coalesce('-' || (l ->> 'taken_back'), ''), '+' order by j) from jsonb_array_elements(d -> 'lines') with ordinality y(l, j)),
        d ->> 'carrier_name', d ->> 'tracking_code', 'without ' || (d ->> 'left_out'), case when (d ->> 'taken_back')::boolean then 'taken back' end), ', ' order by i)
       from jsonb_array_elements(s -> 'deliveries') with ordinality x(d, i))) end
$f$;
create or replace function pg_temp.way(p_k text) returns text language sql as $f$ select pg_temp.short(pg_temp.reads(2, 102, p_k) -> 'shipment') $f$;
-- the same as it is kept, for whoever may not read it now
create or replace function pg_temp.kept(p_k text) returns text language sql as $f$ select pg_temp.short(public.interworkspace_shipment(pg_temp.row_of(p_k))) $f$;
-- what the buyer's books and stock hold: bills, postings, movements, receipts and payments
create or replace function pg_temp.books() returns text language sql as $f$
  select concat_ws(' ', (select count(*) from public.purchase_documents where workspace_id = pg_temp.u(102)), (select count(*) from public.invoices where workspace_id = pg_temp.u(102)),
    (select count(*) from public.stock_movements where workspace_id = pg_temp.u(102)), (select count(*) from public.purchase_order_receipts where workspace_id = pg_temp.u(102)),
    (select count(*) from public.interworkspace_changes c join public.interworkspace_orders o on o.id = c.order_id where o.buyer_workspace_id = pg_temp.u(102)))
$f$;
create or replace function pg_temp.switch(n int, p_ws int, p_on boolean) returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.set_feature_flags(%L, %L) ->> ''interWorkspaceOrders''', pg_temp.u(p_ws), jsonb_build_object('interWorkspaceOrders', p_on)))
$f$;

-- ── the day the seller ships ────────────────────────────────────────────────────────────────────────────
do $do$ begin perform pg_temp.joined('a', pg_temp.two()); end $do$;
create temp table before as select pg_temp.bought('a') as bought, pg_temp.books() as books;
select is(pg_temp.way('a'), 'nothing', 'a joined order says nothing of a shipment while the seller said nothing');
select is(pg_temp.ships('a', 10), '1', 'the seller says the day it ships the order');
select is(pg_temp.way('a'), '10 | 1 0/0/0 +10, 2 0/0/0 +10', 'the buyer reads it at once, for the order and for each line');
select is(pg_temp.bought('a'), (select bought from before), 'the day wanted, the lines and the revision of the purchase order are as they were sent');
select is(pg_temp.stands('a') || ' / ' || pg_temp.said('a'), 'in_sync / nothing', 'the two documents agree as before, and nothing waits for an answer');
select is((select concat_ws(' ', o ->> 'seller_ships_on' = (pg_temp.today() + 10)::text, o #>> '{lines,0,seller_ships_on}' = (pg_temp.today() + 10)::text, o ->> 'expected_on')
  from (select public.purchase_order_json((pg_temp.row_of('a')).purchase_order_id) as o) x), 't t', 'the purchase order names the seller''s day beside the wanted one');
select is(pg_temp.ships('a', 14), '2', 'the seller moves the day');
select is(pg_temp.way('a'), '14 | 1 0/0/0 +14, 2 0/0/0 +14', 'the buyer reads the new one');
select is(pg_temp.ships('a', null, '{"11": 12, "12": null}'), '3', 'the seller says a day for one line and none for the order');
select is(pg_temp.way('a'), '- | 1 0/0/0 +12, 2 0/0/0', 'the buyer reads the day of that line alone');
select is(pg_temp.ships('a', null, '{"11": null}'), '4', 'the seller takes the last day back');
select is(pg_temp.way('a'), 'nothing', 'cleared, the purchase order has no day of the seller');
select is(pg_temp.reads(1, 101, 'a') ? 'shipment', false, 'the seller reads its own order, not what the buyer was told');

-- ── what left ───────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.delivers('a', '{"11": "3"}', pg_temp.u(901)), '2', 'three of five desks leave');
select is(pg_temp.way('a'), '- | 1 3/3/3, 2 0/0/0 | #1 1x3', 'the buyer reads three shipped, three on their way, and a receipt proposes three');
select is(pg_temp.bought('a'), (select bought from before), 'nothing is received, and the order is as it was sent');
select is(pg_temp.books(), (select books from before), 'no bill, invoice, stock movement, receipt or change arises at the buyer');
select is(pg_temp.delivers('a', '{"11": "3"}', pg_temp.u(901)), 'true', 'the same delivery sent again is the one there is');
do $do$ begin perform public.interworkspace_tell_shipment((pg_temp.row_of('a')).id); perform public.interworkspace_tell_shipment((pg_temp.row_of('a')).id); end $do$;
select is(pg_temp.way('a'), '- | 1 3/3/3, 2 0/0/0 | #1 1x3', 'told again and again it is one delivery');
select is(pg_temp.tracks('a', 'Colissimo', '6A123'), '6A123', 'the seller says later who carries it');
select is(pg_temp.way('a'), '- | 1 3/3/3, 2 0/0/0 | #1 1x3 Colissimo 6A123', 'the buyer reads the carrier and the code');
select is(pg_temp.tracks('a', null, null), null, 'the seller takes the carrier back');
select is(pg_temp.way('a'), '- | 1 3/3/3, 2 0/0/0 | #1 1x3', 'the buyer reads none');
select is(pg_temp.receive('a', 1, '2'), 'partly_received', 'the buyer records two of the three');
select is(pg_temp.way('a'), '- | 1 3/1/1, 2 0/0/0 | #1 1x3', 'one is still on its way');
select is(pg_temp.delivers('a', '{"11": "2", "12": "2"}'), '0,0', 'the rest leaves');
select is(pg_temp.way('a'), '- | 1 5/3/3, 2 2/2/2 | #1 1x3, #2 1x2+2x2', 'a second delivery has the next number and both its lines');
select is(pg_temp.receive('a', 1, '3'), 'partly_received', 'the buyer records the other three');
select is(pg_temp.receive('a', 2, '2'), 'received', 'and the lamps');
select is(pg_temp.way('a'), '- | 1 5/0/0, 2 2/0/0 | #1 1x3, #2 1x2+2x2', 'nothing is on its way any more');
select is(pg_temp.tracks('a', 'DHL', 'X1'), 'X1', 'a code said of an order that was received whole goes through');
select is(pg_temp.ships('a', 3), '5', 'and so does a ship day');
select is((select seller_ships_on from public.purchase_orders where id = (pg_temp.row_of('a')).purchase_order_id), null, 'an order that was received whole takes no day');
select is(pg_temp.reads(1, 101, 'a')::text !~ '(received_|on_the_way|receipt|seller_ships_on)', true, 'the seller reads nothing of the receipts');

do $do$ begin perform pg_temp.joined('b', pg_temp.two()); perform pg_temp.must('"' || pg_temp.delivers('b', '{"11": "3"}') || '"'); end $do$;
select is(pg_temp.receive('b', 1, '3'), 'partly_received', 'all three arrive');
select is(pg_temp.way('b'), '- | 1 3/0/0, 2 0/0/0 | #1 1x3', 'none is on its way');
do $do$ begin perform pg_temp.joined('c', pg_temp.two()); perform pg_temp.must('"' || pg_temp.delivers('c', '{"11": "3"}') || '"'); end $do$;
select is(pg_temp.receive('c', 1, '5'), 'partly_received', 'the buyer records five where three were told');
select is(pg_temp.way('c'), '- | 1 3/0/0, 2 0/0/0 | #1 1x3', 'never fewer than none are on their way');

-- ── what came back ──────────────────────────────────────────────────────────────────────────────────────
do $do$ begin perform pg_temp.joined('d', pg_temp.two()); perform pg_temp.must('"' || pg_temp.delivers('d', '{"11": "3"}') || '"'); end $do$;
select is(pg_temp.takes_back('d', '1'), '{', 'the seller takes one of the three back');
select is(pg_temp.way('d'), '- | 1 2/2/2, 2 0/0/0 | #1 1x3-1', 'the delivery says so, and two are on their way');
select is(pg_temp.takes_back('d', '2'), '{', 'and the other two');
select is(pg_temp.way('d'), '- | 1 0/0/0, 2 0/0/0 | #1 1x3-3 taken back', 'the delivery stays and is marked as taken back');

do $do$ declare i jsonb; begin
  perform pg_temp.joined('v', jsonb_build_array(pg_temp.desks(11, '2'))); perform pg_temp.must('"' || pg_temp.delivers('v', '{"11": "2"}') || '"');
  i := pg_temp.must(pg_temp.as_user(1, format('select public.prepare_order_invoice_v1(%L, %L, %L, %L)::text', pg_temp.u(101), (pg_temp.row_of('v')).sales_order_id, pg_temp.today(), pg_temp.today() + 30)));
  i := pg_temp.must(pg_temp.as_user(1, format('select public.invoice_customer_order_v1(%L, %L, %s, gen_random_uuid())::text', pg_temp.u(101), (pg_temp.row_of('v')).sales_order_id, i ->> 'draft_revision')));
  insert into t values ('v invoice', (i ->> 'invoice_id')::uuid);
end $do$;
select is(pg_temp.way('v'), '- | 1 2/2/2 | #1 1x2', 'the seller invoices what it delivered: the buyer reads the delivery as before');
do $do$ begin perform pg_temp.must(pg_temp.as_user(1, format('select public.issue_invoice_credit_note_v1(%L, %L, gen_random_uuid(), %L, null, ''{"to": "origin"}'')::text', pg_temp.u(101), (select id from t where k = 'v invoice'),
  jsonb_build_array(jsonb_build_object('line_id', pg_temp.u(11), 'quantity', '2'))))); end $do$;
select is(pg_temp.way('v'), '- | 1 0/0/0 | #1 1x2-2 taken back', 'credited with its goods, the delivery is marked as taken back');

-- ── lines without a match ───────────────────────────────────────────────────────────────────────────────
do $do$ declare r public.customer_order_revisions; begin
  perform pg_temp.joined('e', jsonb_build_array(pg_temp.desks(11, '5')));
  perform pg_temp.must(pg_temp.as_user(1, format('select public.amend_customer_order_v1(%L, %L)::text', pg_temp.u(101), (pg_temp.row_of('e')).sales_order_id)));
  select * into r from public.customer_order_revisions where order_id = (pg_temp.row_of('e')).sales_order_id and status = 'draft';
  perform pg_temp.must(pg_temp.as_user(1, format('select public.save_customer_order_draft_v1(%L, %L, %s, %L, %L, %L, '''', '''', %L)::text', pg_temp.u(101), r.order_id, r.draft_version, pg_temp.u(301),
    r.ordered_on, r.requested_on, r.lines || pg_temp.lamps(13, '2'))));
  perform pg_temp.must(pg_temp.confirm('e'));
end $do$;
select is(pg_temp.delivers('e', '{"11": "1", "13": "2"}'), '4,0', 'the seller delivers a line the buyer has not agreed to');
select is(pg_temp.way('e'), '- | 1 1/1/1 | #1 1x1 without 1', 'the buyer reads its own line, and that one line was left out');
select is(pg_temp.reads(2, 102, 'e') #>> '{shipment}' ~ 'Lamp', false, 'without its words');
select is(pg_temp.ships('e', null, '{"13": 9}'), '1', 'a day for that line goes through');
select is((pg_temp.answer(2, 102, 'e', 'seller'))::jsonb ->> 'state', 'applied', 'the buyer agrees to the new line');
select is(pg_temp.way('e'), '- | 1 1/1/1, 2 2/2/2 +9 | #1 1x1+2x2', 'the amended order takes what stands: the day, and the line that left before');

-- ── joined later, and drafts ────────────────────────────────────────────────────────────────────────────
do $do$ declare s uuid; o uuid; begin
  s := (pg_temp.must(pg_temp.as_user(1, format('select public.save_customer_order_draft_v1(%L, null, null, %L, %L, null, '''', '''', %L)::text', pg_temp.u(101), pg_temp.u(301), pg_temp.today(), pg_temp.two()))) ->> 'order_id')::uuid;
  perform pg_temp.must(pg_temp.as_user(1, format('select public.confirm_customer_order_v1(%L, %L, 1, %s)::text', pg_temp.u(101), s,
    (select r.draft_version from public.customer_order_revisions r where r.order_id = s))));
  o := (pg_temp.must(pg_temp.as_user(1, format('select public.propose_counterpart_v1(%L, ''sales_order'', %L, %L, 1, gen_random_uuid())::text', pg_temp.u(101), s, pg_temp.u(102)))) ->> 'id')::uuid;
  insert into t values ('f', o);
end $do$;
select is(pg_temp.ships('f', 8) || ' ' || pg_temp.delivers('f', '{"11": "3"}'), '1 2', 'the seller ships an order whose proposal waits');
select is(pg_temp.way('f'), 'nothing', 'a proposal tells nothing of it');
do $do$ begin perform pg_temp.must(pg_temp.as_user(2, format('select public.accept_counterpart_v1(%L, %L, 1, gen_random_uuid())::text', pg_temp.u(102), (select id from t where k = 'f')))); end $do$;
select is(pg_temp.way('f'), 'nothing', 'nor does the buyer''s draft');
select is((select pg_temp.as_user(2, format('select public.mark_purchase_order_sent_v1(%L, %L, %s, gen_random_uuid()) #>> ''{lines,0,seller_ships_on}''', pg_temp.u(102), p.id, p.revision))
  from public.purchase_orders p where p.id = (pg_temp.row_of('f')).purchase_order_id), (pg_temp.today() + 8)::text, 'ordered, it takes the day that stands');
select is(pg_temp.way('f'), '8 | 1 3/3/3 +8, 2 0/0/0 +8 | #1 1x3', 'and the delivery, once');
do $do$ begin perform pg_temp.joined('q', pg_temp.two(), false, false); end $do$;
select is(pg_temp.delivers('q', '{"11": "1"}', gen_random_uuid(), 'quote'), '4', 'the seller delivers from the accepted quote');
select is(pg_temp.way('q'), '- | 1 1/1/1, 2 0/0/0 | #1 1x1', 'the buyer reads that too');

-- ── the buyer's order takes nothing ─────────────────────────────────────────────────────────────────────
do $do$ begin perform pg_temp.joined('g', pg_temp.two()); perform pg_temp.must(pg_temp.buyer_does('g', 'cancel_purchase_order_v1', 'Not needed')); end $do$;
select is(pg_temp.ships('g', 5) || ' ' || pg_temp.delivers('g', '{"11": "3"}'), '1 2', 'the seller''s commands go through while the buyer''s order is cancelled');
select is(pg_temp.way('g'), 'nothing', 'and the cancelled order takes nothing');
do $do$ begin perform pg_temp.joined('h', pg_temp.two()); perform pg_temp.must('"' || pg_temp.delivers('h', '{"11": "3"}') || '"'); perform pg_temp.must('"' || pg_temp.receive('h', 1, '1') || '"');
  perform pg_temp.must(pg_temp.buyer_does('h', 'close_purchase_order_rest_v1', 'Enough')); end $do$;
select is(pg_temp.delivers('h', '{"11": "2"}'), '0', 'the seller delivers on after the buyer closed the rest');
select is(pg_temp.way('h'), '- | 1 3/2/0, 2 0/0/0 | #1 1x3', 'the closed order takes nothing new, and no receipt is proposed');

-- ── the function off, the link ended ────────────────────────────────────────────────────────────────────
do $do$ begin perform pg_temp.joined('i', pg_temp.two()); perform pg_temp.must('"' || pg_temp.delivers('i', '{"11": "1"}') || '"'); end $do$;
select is(pg_temp.switch(1, 101, false), 'false', 'the seller switches the function off');
select is(pg_temp.ships('i', 6) || ' ' || pg_temp.delivers('i', '{"11": "1"}') || ' ' || pg_temp.way('i'), '1 3 - | 1 1/1/1, 2 0/0/0 | #1 1x1', 'its commands go through, and the buyer keeps what it was told');
select is(pg_temp.switch(1, 101, true) || ' ' || pg_temp.way('i'), 'true 6 | 1 2/2/2 +6, 2 0/0/0 +6 | #1 1x1, #2 1x1', 'on again, what stands is told once');
select is(pg_temp.switch(2, 102, false) || ' ' || pg_temp.delivers('i', '{"11": "1"}') || ' ' || pg_temp.kept('i'), 'false 2 6 | 1 2/2/2 +6, 2 0/0/0 +6 | #1 1x1, #2 1x1', 'off at the buyer, nothing is told');
select is(pg_temp.switch(2, 102, true) || ' ' || pg_temp.way('i'), 'true 6 | 1 3/3/3 +6, 2 0/0/0 +6 | #1 1x1, #2 1x1, #3 1x1', 'and on again it is');
select is(pg_temp.as_user(3, format('select public.counterparts_v1(%L)::text', pg_temp.u(102))) || pg_temp.as_user(5, format('select public.counterparts_v1(%L)::text', pg_temp.u(103))), '[][]',
  'a person of the buyer without the right to purchase and a third business read nothing');
select is(pg_temp.as_user(2, 'select count(*)::text from public.interworkspace_deliveries'), 'ERR 42501', 'the table is read by nobody directly');
select is(pg_temp.reads(2, 102, 'i')::text ~ (select string_agg(d.id::text, '|') from public.goods_deliveries d where d.workspace_id = pg_temp.u(101)), false, 'the buyer reads no id of a delivery of the seller');
do $do$ begin perform pg_temp.must(pg_temp.as_user(1, format('select to_jsonb(public.revoke_billing_party_link_v1(%L))::text', pg_temp.u(501)))); end $do$;
select is(pg_temp.ships('i', 20) || ' ' || pg_temp.delivers('i', '{"11": "1"}') || ' ' || pg_temp.way('i'), '2 1 6 | 1 3/3/3 +6, 2 0/0/0 +6 | #1 1x1, #2 1x1, #3 1x1',
  'the link ended: the seller''s commands go through, the buyer keeps what it was told and learns nothing new');

-- ── what is on order arrives on the seller's day ────────────────────────────────────────────────────────
insert into public.members (id, workspace_id, status) values (pg_temp.u(302), pg_temp.u(102), 'customer');
insert into public.purchase_orders (id, workspace_id, year, number, supplier_id, currency, expected_on, state, sent_at, sent_via, seller_ships_on, created_by_member_id)
  values (pg_temp.u(701), pg_temp.u(102), 2020, 1, pg_temp.u(401), 'EUR', pg_temp.today() + 20, 'draft', null, null, pg_temp.today() + 9, pg_temp.u(202));
insert into public.purchase_order_lines (workspace_id, order_id, line_no, service_id, description, quantity, unit, unit_price_cents)
  values (pg_temp.u(102), pg_temp.u(701), 1, pg_temp.u(431), 'Shelf', 4, 'piece', 100);
update public.purchase_orders set state = 'sent', sent_at = now(), sent_via = 'print' where id = pg_temp.u(701);
insert into t select 'supply', (pg_temp.must(pg_temp.as_user(2, format('select public.save_customer_order_draft_v1(%L, null, null, %L, %L, null, '''', '''', %L)::text', pg_temp.u(102), pg_temp.u(302), pg_temp.today(),
  jsonb_build_array(pg_temp.line(21, 'Shelf', '4', '30', 'piece', jsonb_build_object('supply', 'goods', 'item_id', pg_temp.u(431))))))) ->> 'order_id')::uuid;
create or replace function pg_temp.arrives() returns int language sql as $f$
  select (jsonb_path_query_first(pg_temp.must(pg_temp.as_user(2, format('select public.order_supply_v1(%L, %L)::text', pg_temp.u(102), (select id from t where k = 'supply')))), 'strict $.**.expected_on') #>> '{}')::date - pg_temp.today()
$f$;
select is(pg_temp.arrives(), 9, 'what is on order is expected on the seller''s day, not on the wanted one');
update public.purchase_order_lines set seller_ships_on = pg_temp.today() + 4 where order_id = pg_temp.u(701);
select is(pg_temp.arrives(), 4, 'and on the day of the line where the seller said one');

select * from finish();
rollback;
