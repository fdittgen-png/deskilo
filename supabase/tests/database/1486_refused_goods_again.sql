-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Goods the buyer refused are sent again on the order they came from. The example, worked out by hand: 8 desks ordered and sent, 5
-- accepted, 3 refused; the seller takes the 3 back to send them again, sends 3, and they are accepted: 8 delivered, 8 accepted and 8
-- invoiced, one invoice and no credit note. Then what closes the matter, what a credit note, a void or a correction does to goods
-- that are still to be sent again, and the buyer whose order is not linked. A desk costs the seller 2.50. Rolled back.
begin;
select plan(101);


create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8571-%s', lpad((n + 571000000)::text, 12, '0'))::uuid
$f$;
-- a statement as user n (an assistant acting for them when p_client): its answer, or ERR, the code and the detail
create or replace function pg_temp.as_user(n int, p_sql text, p_client boolean default false) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')
    || case when p_client then '{"client_id": "assistant-goods"}'::jsonb else '{}'::jsonb end)::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := btrim('ERR ' || sqlstate || ' ' || coalesce(nullif(d, ''), case when sqlstate !~ '^DK' then sqlerrm end, ''));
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
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'again-' || n || '@deskilo.test', '',
       now(), now(), now() from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, vat_id, legal_id, street, city, postal_code, address,
                               role_permissions, feature_flags)
select pg_temp.u(w), t, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(o), 'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
       '4 avenue de Castelnau, 34120 Pézenas', '{"admin": ["issueInvoices"], "member": []}',
       '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "customerQuotes": true, "salesOrders": true, "purchases": true,
         "supplyExpenses": true, "purchaseOrders": true, "stockManagement": true, "interWorkspaceOrders": true, "goodsDelivery": true, "stockReturns": true, "invoiceCreditNotes": true, "configurableSettings": true}'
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

-- ── goods ───────────────────────────────────────────────────────────────────────────────────────────────
-- desks (421), a lamp made of a foot and two shades (424 of 422 and 423), and a chair of the buyer that is not linked (431)
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(421), pg_temp.u(101), 'Desk', 10000, true, 'piece', 'none', true), (pg_temp.u(422), pg_temp.u(101), 'Foot', 0, true, 'piece', 'none', true),
  (pg_temp.u(423), pg_temp.u(101), 'Shade', 0, true, 'piece', 'none', true), (pg_temp.u(424), pg_temp.u(101), 'Lamp', 5000, true, 'piece', 'none', true),
  (pg_temp.u(431), pg_temp.u(104), 'Chair', 0, true, 'piece', 'none', true);
insert into public.item_compositions (id, workspace_id, item_id, revision, valid_from) values (pg_temp.u(701), pg_temp.u(101), pg_temp.u(424), 1, '2020-01-01');
insert into public.item_composition_parts (workspace_id, composition_id, position, component_item_id, quantity, unit, waste_percent) values
  (pg_temp.u(101), pg_temp.u(701), 0, pg_temp.u(422), 1, 'piece', 0), (pg_temp.u(101), pg_temp.u(701), 1, pg_temp.u(423), 2, 'piece', 0);
create function pg_temp.main() returns uuid language sql stable as $f$ select l.id from public.stock_locations l where l.workspace_id = pg_temp.u(101) and l.code = 'MAIN' $f$;
do $do$
declare n int;
begin
  foreach n in array array[421, 422, 423] loop
    perform pg_temp.must(pg_temp.as_user(1, format('select public.stock_move_v1(%L, gen_random_uuid(), %L::jsonb, ''receipt'')::text', pg_temp.u(101),
      jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(n), 'quantity', '900', 'to', pg_temp.main(), 'new_lot', '{"total_cost_minor": 225000}'::jsonb,
        'from', (select l.id from public.stock_locations l where l.workspace_id = pg_temp.u(101) and l.kind = 'supplier' order by l.created_datetime limit 1))))));
  end loop;
end $do$;

-- ── what the two businesses do ──────────────────────────────────────────────────────────────────────────
create function pg_temp.sales(p_k text) returns uuid language sql stable as $f$ select (pg_temp.row_of(p_k)).sales_order_id $f$;
create function pg_temp.purchase(p_k text) returns public.purchase_orders language sql stable as $f$
  select o from public.purchase_orders o where o.id = (pg_temp.row_of(p_k)).purchase_order_id $f$;
-- an order of this many of an item, confirmed by the seller and sent by the buyer
create function pg_temp.ordered(p_k text, p_qty text, p_item int default 421, p_more jsonb default '{}') returns void language sql as $f$
  select pg_temp.joined(p_k, jsonb_build_array(pg_temp.line(11, 'Goods', p_qty, '100', 'piece', jsonb_build_object('supply', 'goods', 'item_id', pg_temp.u(p_item)) || p_more)));
  select pg_temp.must(pg_temp.as_user(2, format('select public.mark_purchase_order_sent_v1(%L, %L, %s, gen_random_uuid())::text', pg_temp.u(102), (o).id, (o).revision)))
    from pg_temp.purchase(p_k) o where (o).state = 'draft'
$f$;
-- the seller sends a parcel of this many: ok, or the refusal
create function pg_temp.ships(p_k text, p_qty text) returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.as_user(1, format('select public.deliver_goods_v1(%L, ''order'', %L, %L, gen_random_uuid())::text', pg_temp.u(101), pg_temp.sales(p_k),
    jsonb_build_array(jsonb_build_object('line_id', pg_temp.u(11), 'quantity', p_qty))));
  -- parcels of one transaction share a moment: each gets one of its own, in the order they left
  update public.goods_deliveries d set delivered_at = now() - interval '1 hour' + n.i * interval '1 minute'
    from (select x.delivery_id, x.number as i from public.interworkspace_deliveries x where x.order_id = (select id from t where k = p_k)) n where n.delivery_id = d.id;
  return case when v like 'ERR%' then replace(v, pg_temp.u(11)::text, 'line') else 'ok' end;
end $f$;
-- the buyer books what it accepts and what it refuses
create function pg_temp.books(p_k text, p_accepted text, p_refused text default '0', p_more jsonb default '{}') returns text language sql as $f$
  select case when v like 'ERR%' then v else 'ok' end from (select pg_temp.as_user(2, format('select public.record_purchase_order_receipt_v1(%L, %L, %s, %L, %L, '''', gen_random_uuid())::text',
    pg_temp.u(102), (o).id, (o).revision, pg_temp.today(), jsonb_build_array(jsonb_build_object('line_no', 1, 'quantity', p_accepted, 'rejected_quantity', p_refused,
      'rejection_reason', case when p_refused <> '0' then 'Scratched' else '' end) || p_more))) as v from pg_temp.purchase(p_k) o) x
$f$;
-- the sales of a parcel, the item with the lowest id first
create function pg_temp.sold(p_k text, p_parcel int) returns uuid[] language sql stable as $f$
  select array_agg(gm.movement_id order by m.item_id) from public.interworkspace_deliveries x join public.goods_delivery_lines l on l.delivery_id = x.delivery_id
    join public.goods_delivery_movements gm on gm.delivery_line_id = l.id join public.stock_movements m on m.id = gm.movement_id
   where x.order_id = (select id from t where k = p_k) and x.number = p_parcel
$f$;
-- the seller takes this many of each item of a parcel back; p_again: true sent again, false closed, null nothing said
create function pg_temp.takes(p_k text, p_parcel int, p_qty text[], p_again boolean, p_return uuid default gen_random_uuid(), p_request uuid default gen_random_uuid()) returns text language sql as $f$
  select case when v like 'ERR%' then replace(v, pg_temp.u(11)::text, 'line') else 'ok' end from (select pg_temp.as_user(1, format('select public.stock_return_v1(%L, %L, %L, ''customer'', %L)::text',
    pg_temp.u(101), p_request, p_return, jsonb_agg(jsonb_strip_nulls(jsonb_build_object('return_line_id', md5(p_return::text || s.i)::uuid, 'source_movement_id', s.id,
      'location', pg_temp.main(), 'quantity', p_qty[s.i], 'again', p_again)) order by s.i))) as v
    from unnest(pg_temp.sold(p_k, p_parcel)) with ordinality s (id, i)) x
$f$;
-- the whole order invoiced; the invoice is known as p_k
create function pg_temp.bills(p_k text) returns void language plpgsql as $f$
declare d jsonb;
begin
  d := pg_temp.must(pg_temp.as_user(1, format('select public.prepare_order_invoice_v1(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.sales(p_k), pg_temp.today(), pg_temp.today() + 30)));
  insert into t select p_k || ' invoice', (pg_temp.must(pg_temp.as_user(1, format('select public.invoice_customer_order_v1(p_workspace_id => %L, p_order_id => %L, p_draft_revision => %s, p_request_id => gen_random_uuid()%s)::text',
    pg_temp.u(101), pg_temp.sales(p_k), d ->> 'draft_revision', case when d ->> 'review_digest' is null then '' else format(', p_reviewed_digest => %L', d ->> 'review_digest') end))) ->> 'invoice_id')::uuid;
end $f$;
-- a credit note for this many of the line, the goods back where they left; known as p_name
create function pg_temp.credits(p_k text, p_name text, p_qty text) returns void language sql as $f$
  insert into t select p_name, (pg_temp.must(pg_temp.as_user(1, format('select public.issue_invoice_credit_note_v1(p_workspace_id => %L, p_invoice_id => %L, p_request_id => gen_random_uuid(), p_lines => %L, p_reason => %L, p_goods => %L)::text',
    pg_temp.u(101), i.id, jsonb_build_array(jsonb_build_object('line_id', i.lines #>> '{0,commercial,line_id}', 'quantity', p_qty)), 'Scratched', '{"to": "origin"}'))) ->> 'invoice_id')::uuid
    from public.invoices i where i.id = (select id from t where k = p_k || ' invoice')
$f$;
create function pg_temp.voids(p_name text) returns text language sql as $f$
  select coalesce(nullif(pg_temp.as_user(1, format('select public.void_invoice(%L)::text', (select id from t where k = p_name))), ''), 'ok')
$f$;

-- ── how it stands ───────────────────────────────────────────────────────────────────────────────────────
-- the seller: delivered and left; the buyer: accepted, refused, of it sent again, the state, and shipped / on the way / proposed
create function pg_temp.stands(p_k text) returns text language sql as $f$
  select format('A %s, left %s; B %s in, %s refused, %s again, %s; %s', (select trim_scale(sum(g.delivered)) from public.goods_delivered(pg_temp.u(101), 'order', pg_temp.sales(p_k)) g),
      (select trim_scale(sum(g.quantity_left)) from public.order_goods_left(pg_temp.sales(p_k)) g), trim_scale(l.received_quantity), trim_scale(l.rejected_quantity), trim_scale(l.replaced_quantity),
      (pg_temp.purchase(p_k)).state, (select concat_ws('/', x ->> 'shipped', x ->> 'on_the_way', x ->> 'proposed') from (
        select e #> '{shipment,lines,0}' as x from jsonb_array_elements(pg_temp.must(pg_temp.as_user(2, format('select public.counterparts_v1(%L)::text', pg_temp.u(102))))) e
         where e ->> 'id' = (select id::text from t where k = p_k)) y))
    from public.purchase_order_lines l where l.order_id = (pg_temp.purchase(p_k)).id and l.line_no = 1
$f$;
create function pg_temp.on_hand(p_item int default 421) returns text language sql as $f$
  select trim_scale(sum(b.quantity))::text from public.stock_balances b where b.item_id = pg_temp.u(p_item) and b.location_id = pg_temp.main() $f$;
-- the goods the customer has of the order and what they cost
create function pg_temp.cost(p_k text) returns text language sql as $f$
  select trim_scale(c.quantity) || ' for ' || round(c.cost) from public.sales_contribution_left(pg_temp.u(101), null, pg_temp.sales(p_k)) c $f$;
-- 8 sent, 5 accepted, 3 refused and taken back to be sent again
create function pg_temp.refused_three(p_k text) returns void language plpgsql as $f$
declare v text;
begin
  perform pg_temp.ordered(p_k, '8');
  v := concat_ws(' ', pg_temp.ships(p_k, '8'), pg_temp.books(p_k, '5', '3'), pg_temp.takes(p_k, 1, '{3}', true));
  if v <> 'ok ok ok' then raise exception 'setup: %', v; end if;
end $f$;
-- an answer without what differs from run to run
create function pg_temp.short(p text) returns text language sql immutable as $f$ select left(regexp_replace(p, '[0-9a-f]{8}-[0-9a-f-]{27}', 'id', 'g'), 200) $f$;

-- ── the example ─────────────────────────────────────────────────────────────────────────────────────────
do $do$ begin perform pg_temp.ordered('m', '8'); perform pg_temp.ships('m', '8'); perform pg_temp.bills('m'); end $do$;
select is(pg_temp.stands('m') || ' | ' || pg_temp.on_hand() || ' | ' || pg_temp.cost('m'), 'A 8, left 0; B 0 in, 0 refused, 0 again, sent; 8/8/8 | 892 | 8 for 2000', '8 are sent and invoiced');
do $do$ begin perform pg_temp.books('m', '5', '3'); end $do$;
select is(pg_temp.stands('m'), 'A 8, left 0; B 5 in, 3 refused, 0 again, received; 8/0/0', '5 accepted, 3 refused: nobody said yet that others come');
select is(pg_temp.as_user(1, format('select (public.stock_reversible_v1(%L, %L) #>> ''{0,may_go_again}'')', pg_temp.u(101), pg_temp.sold('m', 1))), 'true', 'whoever takes the 3 back is asked');
do $do$ begin perform pg_temp.takes('m', 1, '{3}', true); end $do$;
select is(pg_temp.stands('m') || ' | ' || pg_temp.on_hand() || ' | ' || pg_temp.cost('m'), 'A 5, left 3; B 5 in, 3 refused, 3 again, partly_received; 5/0/0 | 895 | 5 for 1250', 'taken back to be sent again: 3 are open on both sides');
select is(pg_temp.as_user(1, format('select (public.stock_reversible_v1(%L, %L) #>> ''{0,reversals,0,again}'')', pg_temp.u(101), pg_temp.sold('m', 1))), 'true', 'the answer is kept with the return');
select is((select public.customer_order_delivery(o) ->> 'state' from public.customer_orders o where o.id = pg_temp.sales('m')), 'partial', 'the order reads as delivered in part');
select is(pg_temp.ships('m', '4'), 'ERR DKJ03 line:3', 'no more than the 3 leave again');
select is(pg_temp.ships('m', '3') || '; ' || pg_temp.stands('m') || ' | ' || pg_temp.on_hand() || ' | ' || pg_temp.cost('m'),
  'ok; A 8, left 0; B 5 in, 3 refused, 3 again, partly_received; 8/3/3 | 892 | 8 for 2000', 'the 3 are sent: on their way, and the goods cost what 8 cost, not 11');
select is(pg_temp.books('m', '3') || '; ' || pg_temp.stands('m'), 'ok; A 8, left 0; B 8 in, 3 refused, 3 again, received; 8/0/0', 'accepted: 8 delivered, 8 accepted, the order is complete');
select is((select count(*) || ' of ' || string_agg(i.lines #>> '{0,commercial,quantity}', ',') from public.invoices i where i.workspace_id = pg_temp.u(101)), '1 of 8', 'one invoice over 8 and no credit note');
select is(pg_temp.ships('m', '1') || '; ' || left(pg_temp.books('m', '1'), 9), 'ERR DKJ03 line:0; ERR DKG32', 'then the order takes nothing more on either side');

-- ── closed ──────────────────────────────────────────────────────────────────────────────────────────────
do $do$ begin perform pg_temp.ordered('c1', '8'); perform pg_temp.ships('c1', '8'); perform pg_temp.books('c1', '5', '3'); perform pg_temp.takes('c1', 1, '{3}', false);
  perform pg_temp.ordered('c2', '8'); perform pg_temp.ships('c2', '8'); perform pg_temp.books('c2', '5', '3'); perform pg_temp.takes('c2', 1, '{3}', null); end $do$;
select is(pg_temp.stands('c1'), 'A 8, left 0; B 5 in, 3 refused, 0 again, received; 5/0/0', 'the matter is closed: nothing is open');
select is(pg_temp.stands('c2') || '; ' || pg_temp.ships('c2', '3'), pg_temp.stands('c1') || '; ERR DKJ03 line:0', 'nothing said is closed');
select is((select string_agg(coalesce(r.goods_again::text, 'null'), ',' order by r.created_datetime, r.goods_again) from public.stock_reversals r where r.source_movement_id in ((pg_temp.sold('c1', 1))[1], (pg_temp.sold('c2', 1))[1])),
  'false,null', 'what was said and what was not are kept apart');

-- ── the credit note ─────────────────────────────────────────────────────────────────────────────────────
do $do$ begin perform pg_temp.refused_three('k1'); perform pg_temp.bills('k1'); perform pg_temp.ships('k1', '3'); perform pg_temp.books('k1', '3'); end $do$;
do $do$ begin perform set_config('again.hand', pg_temp.on_hand(), true); end $do$;
do $do$ begin perform pg_temp.credits('k1', 'k1 two', '2'); end $do$;
select is(pg_temp.on_hand()::int - current_setting('again.hand')::int || '; ' || pg_temp.stands('k1'), '2; A 8, left 0; B 8 in, 3 refused, 3 again, received; 6/0/0', '2 of 8 credited after 3 were sent again: exactly 2 come back');
do $do$ begin perform pg_temp.credits('k1', 'k1 rest', '6'); end $do$;
select is(pg_temp.on_hand()::int - current_setting('again.hand')::int, 8, 'and with the other 6 all 8, no more');
do $do$ begin perform pg_temp.refused_three('k2'); perform pg_temp.bills('k2'); perform set_config('again.hand', pg_temp.on_hand(), true); perform pg_temp.credits('k2', 'k2 note', '3'); end $do$;
select is(pg_temp.on_hand()::int - current_setting('again.hand')::int || '; ' || pg_temp.stands('k2') || '; ' || pg_temp.ships('k2', '3'),
  '0; A 8, left 0; B 5 in, 3 refused, 0 again, received; 5/0/0; ERR DKJ03 line:0', 'the 3 are credited after all: no goods move, and they are not open any more on either side');
select is(pg_temp.voids('k2 note') || '; ' || pg_temp.stands('k2'), 'ok; A 5, left 3; B 5 in, 3 refused, 3 again, partly_received; 5/0/0', 'that credit note void: the 3 are open again');
do $do$ begin perform pg_temp.credits('k2', 'k2 four', '4'); end $do$;
select is(pg_temp.on_hand()::int - current_setting('again.hand')::int || '; ' || pg_temp.stands('k2'), '1; A 8, left 0; B 5 in, 3 refused, 0 again, received; 4/0/0', '4 credited while 3 are open: the 3 first, and 1 of the 5 comes back');
do $do$ begin perform pg_temp.refused_three('k3'); perform pg_temp.bills('k3'); perform pg_temp.ships('k3', '3'); perform set_config('again.hand', pg_temp.on_hand(), true); end $do$;
select is(pg_temp.voids('k3 invoice') || '; ' || (pg_temp.on_hand()::int - current_setting('again.hand')::int), 'ok; 8', 'the invoice void: the 8 that are out come back');
do $do$ begin perform pg_temp.refused_three('k4'); perform pg_temp.bills('k4'); perform set_config('again.hand', pg_temp.on_hand(), true); end $do$;
select is(pg_temp.voids('k4 invoice') || '; ' || (pg_temp.on_hand()::int - current_setting('again.hand')::int) || '; ' || pg_temp.stands('k4'),
  'ok; 5; A 8, left 0; B 5 in, 3 refused, 0 again, received; 0/0/0', 'void while 3 are open: 5 come back, and the 3 are not sent on a void invoice');

-- ── a return that is corrected ──────────────────────────────────────────────────────────────────────────
create function pg_temp.corrects(p_k text) returns text language sql as $f$
  select left(pg_temp.as_user(1, format('select public.stock_return_v1(%L, gen_random_uuid(), gen_random_uuid(), ''correction'', %L)::text', pg_temp.u(101),
    jsonb_build_array(jsonb_build_object('return_line_id', gen_random_uuid(), 'source_movement_id', r.movement_id, 'quantity', '3')))), 3)
    from public.stock_reversals r where r.source_movement_id = (pg_temp.sold(p_k, 1))[1]
$f$;
do $do$ begin perform pg_temp.refused_three('r1'); perform pg_temp.corrects('r1'); perform pg_temp.refused_three('r2'); perform pg_temp.ships('r2', '3'); perform pg_temp.books('r2', '3'); perform pg_temp.corrects('r2'); end $do$;
select is(pg_temp.stands('r1'), 'A 8, left 0; B 5 in, 3 refused, 0 again, received; 8/0/0', 'the return was a mistake: nothing is open any more');
select is(pg_temp.stands('r2'), 'A 11, left 0; B 8 in, 3 refused, 3 again, received; 11/0/0', 'corrected after the 3 arrived: what arrived stays in its place');

-- ── an item made of others ──────────────────────────────────────────────────────────────────────────────
do $do$ begin perform pg_temp.ordered('l', '4', 424); perform pg_temp.ships('l', '4'); perform pg_temp.books('l', '3', '1'); end $do$;
select is(pg_temp.takes('l', 1, '{1,1}', true) || '; ' || pg_temp.stands('l'), 'ok; A 3.5, left 0.5; B 3 in, 1 refused, 0.5 again, partly_received; 3.5/0/0', 'one of the two shades came back: half a lamp, by the part of which least came');
select is(pg_temp.takes('l', 1, '{0.5,1}', false) || '; ' || pg_temp.stands('l'), 'ok; A 3.5, left 0.5; B 3 in, 1 refused, 0.5 again, partly_received; 3/0/0', 'parts closed later open nothing');
do $do$ begin perform pg_temp.ordered('l2', '4', 424); perform pg_temp.ships('l2', '4'); perform pg_temp.books('l2', '3', '1'); end $do$;
select is(pg_temp.takes('l2', 1, '{1,2}', true) || '; ' || pg_temp.stands('l2') || ' | ' || pg_temp.cost('l2'), 'ok; A 3, left 1; B 3 in, 1 refused, 1 again, partly_received; 3/0/0 | 3 for 2250', 'a foot and two shades: one lamp is open again');
select is(pg_temp.ships('l2', '1') || ' ' || pg_temp.books('l2', '1') || '; ' || pg_temp.stands('l2') || ' | ' || pg_temp.cost('l2'), 'ok ok; A 4, left 0; B 4 in, 1 refused, 1 again, received; 4/0/0 | 4 for 3000', 'and arrives');
do $do$ begin perform pg_temp.bills('l2'); perform set_config('again.hand', pg_temp.on_hand(423), true); perform pg_temp.credits('l2', 'l2 note', '1'); end $do$;
select is(pg_temp.on_hand(423)::int - current_setting('again.hand')::int, 2, 'one lamp credited: its two shades come back');

-- ── an order that leaves in one delivery ────────────────────────────────────────────────────────────────
do $do$ begin perform pg_temp.must(pg_temp.as_user(1, format('select public.set_setting(%L, ''sales.partial_delivery'', ''false''::jsonb, ''refused goods test'')::text', pg_temp.u(101)))); perform pg_temp.refused_three('w'); end $do$;
select is(pg_temp.ships('w', '2') || '; ' || pg_temp.ships('w', '3') || '; ' || pg_temp.stands('w'), 'ERR DKJ05 line:3; ok; A 8, left 0; B 5 in, 3 refused, 3 again, partly_received; 8/3/3', 'without partial delivery the 3 leave again, all together');
do $do$ begin delete from public.setting_values where workspace_id = pg_temp.u(101) and key = 'sales.partial_delivery'; end $do$;

-- ── an order of which everything came back ──────────────────────────────────────────────────────────────
-- the seller cancels its order
create function pg_temp.cancels(p_order uuid) returns text language sql as $f$
  select case when v like 'ERR%' then v else v::jsonb ->> 'status' end
    from (select pg_temp.as_user(1, format('select public.cancel_customer_order_v1(%L, %L, ''No good ones left'')::text', pg_temp.u(101), p_order)) as v) x
$f$;
-- the buyer says yes to what the seller asks of it
create function pg_temp.agrees(p_k text) returns text language sql as $f$
  select case when v like 'ERR%' then v else v::jsonb ->> 'state' end from (
    select pg_temp.as_user(2, format('select public.accept_counterpart_change_v1(%L, %L, %s, gen_random_uuid())::text', pg_temp.u(102), c.id, c.number)) as v
      from public.interworkspace_changes c where c.order_id = (select id from t where k = p_k) and c.side = 'seller' and c.state = 'pending') x
$f$;
-- the sales order, the purchase order, and how the two stand to each other
create function pg_temp.both(p_k text) returns text language sql as $f$
  select concat_ws(', ', (select o.status from public.customer_orders o where o.id = pg_temp.sales(p_k)), (pg_temp.purchase(p_k)).state, nullif(concat_ws(' ', s.state, nullif(s.reason, '')), ''))
    from public.interworkspace_sync(pg_temp.row_of(p_k)) s
$f$;
do $do$ begin perform pg_temp.ordered('y1', '8'); perform pg_temp.ships('y1', '8'); perform pg_temp.books('y1', '0', '8'); perform pg_temp.takes('y1', 1, '{5}', true); end $do$;
select is(pg_temp.cancels(pg_temp.sales('y1')), 'ERR DKQ03', '3 of 8 are still out: the order is not cancelled');
do $do$ begin perform pg_temp.takes('y1', 1, '{3}', true); end $do$;
select is(pg_temp.stands('y1') || '; ' || pg_temp.both('y1'), 'A 0, left 8; B 0 in, 8 refused, 8 again, partly_received; 0/0/0; confirmed, partly_received, in_sync', 'all 8 are back to be sent again');
select is(pg_temp.as_user(1, (select format('select public.close_customer_order_rest_v1(%L, %L, %s, ''No good ones left'', gen_random_uuid())::text', pg_temp.u(101), r.order_id, r.revision)
    from public.customer_order_revisions r where r.order_id = pg_temp.sales('y1') and r.status = 'confirmed' and r.superseded_at is null)), 'ERR DKQ16 nothing_delivered', 'there is no rest to close: the order is cancelled instead');
select is(pg_temp.cancels(pg_temp.sales('y1')) || '; ' || pg_temp.both('y1'), 'cancelled; cancelled, partly_received, pending_buyer', 'and it is: the buyer, who booked a refusal, is asked');
select is(pg_temp.agrees('y1') || '; ' || pg_temp.both('y1'), 'applied; cancelled, cancelled, in_sync', 'the buyer agrees: cancelled on both sides, as every linked order');
select is((select trim_scale(sum(g.quantity_left)) || ' left' from public.order_goods_left(pg_temp.sales('y1')) g) || '; ' || left(pg_temp.ships('y1', '1'), 9) || '; ' || left(pg_temp.books('y1', '1'), 9),
  '0 left; ERR DKJ02; ERR DKG32', 'nothing is open any more on either side');
do $do$ begin perform pg_temp.ordered('y2', '8'); perform pg_temp.ships('y2', '8'); perform pg_temp.books('y2', '0', '8'); perform pg_temp.takes('y2', 1, '{5}', true); perform pg_temp.takes('y2', 1, '{3}', false); end $do$;
select is(pg_temp.cancels(pg_temp.sales('y2')), 'ERR DKQ03', 'goods that came back for good still count: the order is invoiced and credited');
do $do$ begin perform pg_temp.ordered('y3', '8'); perform pg_temp.ships('y3', '5'); perform pg_temp.books('y3', '5'); perform pg_temp.ships('y3', '3'); perform pg_temp.books('y3', '0', '3');
  perform pg_temp.takes('y3', 1, '{5}', false); perform pg_temp.takes('y3', 2, '{3}', true); end $do$;
select is(pg_temp.cancels(pg_temp.sales('y3')), 'ERR DKQ03', '5 were accepted and came back too: that matter is closed, so they count');
do $do$ begin perform pg_temp.ordered('y4', '8'); perform pg_temp.ships('y4', '8'); perform pg_temp.takes('y4', 1, '{8}', true); perform pg_temp.books('y4', '8'); end $do$;
select is(pg_temp.cancels(pg_temp.sales('y4')) || '; ' || pg_temp.both('y4'), 'ERR DKQ03 buyer_done; confirmed, received, in_sync',
  'called back on their way, but the buyer booked all 8 as arrived, and a complete purchase order is not cancelled: neither is this one, with a reason of its own');
do $do$ begin perform pg_temp.ordered('y5', '8'); perform pg_temp.ships('y5', '6'); perform pg_temp.takes('y5', 1, '{6}', true); perform pg_temp.books('y5', '6');
  perform pg_temp.must(pg_temp.as_user(2, (select format('select public.close_purchase_order_rest_v1(%L, %L, %s, ''Enough'', gen_random_uuid())::text', pg_temp.u(102), (o).id, (o).revision) from pg_temp.purchase('y5') o))); end $do$;
select is(pg_temp.cancels(pg_temp.sales('y5')), 'ERR DKQ03 buyer_done', 'the same where the buyer closed its rest');
-- an order of 8 nobody else has a copy of, all of it sent; known as p_k
create function pg_temp.alone(p_k text) returns void language plpgsql as $f$
declare q uuid; o uuid;
begin
  q := (pg_temp.must(pg_temp.as_user(1, format('select public.save_customer_quote_draft_v1(%L, null, null, %L, %L, %L, '''', '''', '''', %L)::text', pg_temp.u(101), pg_temp.u(301), pg_temp.today(), pg_temp.today() + 30,
    jsonb_build_array(pg_temp.line(11, 'Goods', '8', '100', 'piece', jsonb_build_object('supply', 'goods', 'item_id', pg_temp.u(421))))))) ->> 'quote_id')::uuid;
  perform pg_temp.must(pg_temp.as_user(1, format('select public.send_customer_quote_v1(%L, %L, 1, %s)::text', pg_temp.u(101), q, (select r.draft_version from public.customer_quote_revisions r where r.quote_id = q))));
  perform pg_temp.must(pg_temp.as_user(1, format('select public.record_customer_quote_decision_v1(%L, %L, 1, ''accepted'', %L, ''email'', ''mail'')::text', pg_temp.u(101), q, pg_temp.today())));
  o := (pg_temp.must(pg_temp.as_user(1, format('select public.create_order_from_quote_v1(%L, %L)::text', pg_temp.u(101), q))) ->> 'order_id')::uuid;
  insert into t values (p_k, o);
  perform pg_temp.must((select pg_temp.as_user(1, format('select public.confirm_customer_order_v1(%L, %L, %s, %s)::text', pg_temp.u(101), r.order_id, r.revision, r.draft_version))
    from public.customer_order_revisions r where r.order_id = o and r.status = 'draft'));
  perform pg_temp.must(pg_temp.as_user(1, format('select public.deliver_goods_v1(%L, ''order'', %L, %L, gen_random_uuid())::text', pg_temp.u(101), o, jsonb_build_array(jsonb_build_object('line_id', pg_temp.u(11), 'quantity', '8')))));
end $f$;
-- the sales order called p_k, with a copy at the buyer or without
create function pg_temp.order_of(p_k text) returns uuid language sql stable as $f$ select coalesce((select o.sales_order_id from public.interworkspace_orders o where o.id = t.id), t.id) from t where t.k = p_k $f$;
-- this many of its first parcel come back, answered with p_again
create function pg_temp.back(p_k text, p_qty text, p_again boolean) returns text language sql as $f$
  select left(pg_temp.as_user(1, format('select public.stock_return_v1(%L, gen_random_uuid(), gen_random_uuid(), ''customer'', %L)::text', pg_temp.u(101), jsonb_build_array(jsonb_build_object(
      'return_line_id', gen_random_uuid(), 'source_movement_id', gm.movement_id, 'location', pg_temp.main(), 'quantity', p_qty, 'again', p_again)))), 1)
    from public.goods_deliveries d join public.goods_delivery_lines l on l.delivery_id = d.id join public.goods_delivery_movements gm on gm.delivery_line_id = l.id where d.source_id = pg_temp.order_of(p_k)
$f$;
do $do$ begin perform pg_temp.alone('alone'); end $do$;
select is(pg_temp.cancels(pg_temp.order_of('alone')) || '; ' || pg_temp.back('alone', '8', true) || '; ' || pg_temp.cancels(pg_temp.order_of('alone')), 'ERR DKQ03; {; cancelled',
  'an order of this business alone: refused while the 8 are out, cancelled once they are all back');

-- ── a return corrected once its order takes no more goods ───────────────────────────────────────────────
-- the return answered with p_again is taken back whole: ok or the refusal, and how many pieces that moved out of the main store
create function pg_temp.undoes(p_k text, p_again boolean) returns text language plpgsql as $f$
declare v text; b int := pg_temp.on_hand()::int;
begin
  select pg_temp.as_user(1, format('select public.stock_return_v1(%L, gen_random_uuid(), gen_random_uuid(), ''correction'', %L)::text', pg_temp.u(101),
      jsonb_build_array(jsonb_build_object('return_line_id', gen_random_uuid(), 'source_movement_id', r.movement_id, 'quantity', trim_scale(r.quantity)::text)))) into strict v
    from public.stock_reversals r join public.goods_delivery_movements gm on gm.movement_id = r.source_movement_id join public.goods_delivery_lines l on l.id = gm.delivery_line_id
    join public.goods_deliveries d on d.id = l.delivery_id where d.source_id = pg_temp.order_of(p_k) and r.goods_again = p_again;
  return case when v like 'ERR%' then v else 'ok' end || ', ' || (b - pg_temp.on_hand()::int);
end $f$;
create function pg_temp.closes(p_k text) returns text language sql as $f$
  select left(pg_temp.as_user(1, format('select public.close_customer_order_rest_v1(%L, %L, %s, ''No good ones left'', gen_random_uuid())::text', pg_temp.u(101), r.order_id, r.revision)), 20)
    from public.customer_order_revisions r where r.order_id = pg_temp.order_of(p_k) and r.status = 'confirmed' and r.superseded_at is null
$f$;
do $do$ begin
  perform pg_temp.ordered('z1', '8'); perform pg_temp.ships('z1', '8'); perform pg_temp.alone('alone z1');
  perform pg_temp.ordered('z2', '8'); perform pg_temp.ships('z2', '8'); perform pg_temp.alone('alone z2');
end $do$;
select is((select string_agg(pg_temp.back(k, '8', true) || ' ' || pg_temp.undoes(k, true), '; ' order by k) from unnest(array['alone z1', 'z1']) k), '{ ok, 8; { ok, 8', 'while the order takes goods such a return is corrected: all 8 are out again');
do $do$ begin perform pg_temp.ordered('z3', '8'); perform pg_temp.ships('z3', '8'); perform pg_temp.alone('alone z3'); perform pg_temp.back('z3', '8', true); perform pg_temp.back('alone z3', '8', true);
  perform pg_temp.cancels(pg_temp.order_of('z3')); perform pg_temp.cancels(pg_temp.order_of('alone z3')); end $do$;
select is((select string_agg((select o.status from public.customer_orders o where o.id = pg_temp.order_of(k)) || ' ' || pg_temp.undoes(k, true), '; ' order by k) from unnest(array['alone z3', 'z3']) k),
  'cancelled ERR DKQ16 cancelled, 0; cancelled ERR DKQ16 cancelled, 0', 'after the cancel it is refused, and nothing moves');
do $do$ begin perform pg_temp.back(k, '2', false), pg_temp.back(k, '3', true), pg_temp.closes(k) from unnest(array['alone z2', 'z2']) k; end $do$;
select is((select string_agg((select (o.closed_at is not null)::text from public.customer_orders o where o.id = pg_temp.order_of(k)) || ' ' || pg_temp.undoes(k, true) || ' ' || pg_temp.undoes(k, false), '; ' order by k) from unnest(array['alone z2', 'z2']) k),
  'true ERR DKQ16 closed, 0 ok, 2; true ERR DKQ16 closed, 0 ok, 2', 'after the rest is closed too; a return answered with closed is corrected as before');

-- ── what the buyer accepted is not sent again ───────────────────────────────────────────────────────────
-- what whoever takes a parcel back reads: whether it is asked, and how much of it may go again
create function pg_temp.asked(p_k text, p_parcel int default 1) returns text language sql as $f$
  select pg_temp.as_user(1, format('select concat_ws('' '', x ->> ''may_go_again'', x ->> ''again_most'') from jsonb_array_elements(public.stock_reversible_v1(%L, %L)) x limit 1', pg_temp.u(101), pg_temp.sold(p_k, p_parcel)))
$f$;
do $do$ begin perform pg_temp.ordered('g1', '8'); perform pg_temp.ships('g1', '8'); perform pg_temp.books('g1', '5', '3'); perform set_config('again.hand', pg_temp.on_hand(), true); end $do$;
select is(pg_temp.asked('g1') || '; ' || pg_temp.takes('g1', 1, '{8}', true) || '; ' || pg_temp.stands('g1') || ' | ' || (pg_temp.on_hand()::numeric - current_setting('again.hand')::numeric),
  'true 3; ERR DKQ16 accepted,3; A 8, left 0; B 5 in, 3 refused, 0 again, received; 8/0/0 | 0', '5 of 8 were accepted: all 8 are not sent again, 3 may be, and nothing moves');
select is(pg_temp.takes('g1', 1, '{3}', true) || '; ' || pg_temp.asked('g1') || '; ' || pg_temp.takes('g1', 1, '{1}', true) || '; ' || pg_temp.takes('g1', 1, '{5}', false) || '; ' || pg_temp.stands('g1'),
  'ok; false 0; ERR DKQ16 accepted,0; ok; A 5, left 3; B 5 in, 3 refused, 3 again, partly_received; 0/0/0', '3 again and the 5 accepted ones closed: both sides have 3 open');
select is(pg_temp.ships('g1', '4') || '; ' || pg_temp.ships('g1', '3') || '; ' || pg_temp.stands('g1') || '; ' || pg_temp.books('g1', '3') || '; ' || pg_temp.stands('g1'),
  'ERR DKJ03 line:3; ok; A 8, left 0; B 5 in, 3 refused, 3 again, partly_received; 3/3/3; ok; A 8, left 0; B 8 in, 3 refused, 3 again, received; 3/0/0', 'the 3 are on their way, and the buyer receives them');
-- closed first, in one parcel of an order that goes on
do $do$ begin perform pg_temp.ordered('g2', '16'); perform pg_temp.ships('g2', '8'); perform pg_temp.books('g2', '5', '3'); perform pg_temp.takes('g2', 1, '{5}', false); perform pg_temp.takes('g2', 1, '{3}', true); end $do$;
select is(pg_temp.stands('g2'), 'A 5, left 11; B 5 in, 3 refused, 3 again, partly_received; 0/0/0', 'the same with more of the order to come');
do $do$ begin perform pg_temp.ships('g2', '8');
  alter table public.interworkspace_deliveries disable trigger user; -- nobody rewrites the moment a row was made
  update public.interworkspace_deliveries x set created_datetime = now() + interval '1 minute', modified_datetime = now() + interval '1 minute' where x.order_id = (select id from t where k = 'g2') and x.number = 2;
  alter table public.interworkspace_deliveries enable trigger user;
  perform public.interworkspace_replaced_settle(pg_temp.row_of('g2')); end $do$;
select is(pg_temp.stands('g2'), 'A 13, left 3; B 5 in, 3 refused, 3 again, partly_received; 8/8/8', 'a parcel that left after the booking is not the one that was booked: the 3 stay open');
-- two parcels of one quantity, the first refused in full and back
do $do$ begin perform pg_temp.ordered('g3', '6'); perform pg_temp.ships('g3', '3'); perform pg_temp.books('g3', '0', '3'); perform pg_temp.ships('g3', '3'); perform pg_temp.takes('g3', 1, '{3}', true); end $do$;
select is(pg_temp.stands('g3') || '; ' || pg_temp.books('g3', '3') || '; ' || pg_temp.stands('g3'),
  'A 3, left 3; B 0 in, 3 refused, 3 again, partly_received; 3/3/3; ok; A 3, left 3; B 3 in, 3 refused, 3 again, partly_received; 3/0/0', 'the first of two alike parcels refused in full and back: both sides agree');
-- the first called back on its way, some of the second refused
do $do$ begin perform pg_temp.ordered('g4', '6'); perform pg_temp.ships('g4', '3'); perform pg_temp.takes('g4', 1, '{3}', true); perform pg_temp.ships('g4', '3'); perform pg_temp.books('g4', '2', '1'); perform pg_temp.takes('g4', 2, '{1}', true); end $do$;
select is(pg_temp.stands('g4'), 'A 2, left 4; B 2 in, 1 refused, 1 again, partly_received; 2/0/0', 'the first called back on its way, one of the second refused: both sides have 4 open');
-- credited instead of sent again: the refused goods are used up
do $do$ begin perform pg_temp.refused_three('g5'); perform pg_temp.bills('g5'); perform pg_temp.credits('g5', 'g5 note', '3'); end $do$;
select is(pg_temp.asked('g5') || '; ' || pg_temp.takes('g5', 1, '{1}', true), 'false 0; ERR DKQ16 accepted,0', 'the 3 refused were credited: none of the 5 accepted goes again in their place');

-- ── before the buyer books ──────────────────────────────────────────────────────────────────────────────
do $do$ begin perform pg_temp.ordered('b1', '8'); perform pg_temp.ships('b1', '8'); perform pg_temp.takes('b1', 1, '{8}', true); end $do$;
select is(pg_temp.stands('b1'), 'A 0, left 8; B 0 in, 0 refused, 0 again, sent; 0/0/0', 'a parcel called back before it arrived is no refusal');
select is(pg_temp.ships('b1', '8') || ' ' || pg_temp.books('b1', '6', '2') || '; ' || pg_temp.stands('b1'), 'ok ok; A 8, left 0; B 6 in, 2 refused, 0 again, received; 8/0/0', 'and is not taken for the goods refused in the next one');
do $do$ begin perform pg_temp.ordered('b2', '8'); perform pg_temp.ships('b2', '8'); perform pg_temp.takes('b2', 1, '{3}', true); perform pg_temp.ships('b2', '3'); end $do$;
select is(pg_temp.stands('b2'), 'A 8, left 0; B 0 in, 0 refused, 0 again, sent; 8/8/8', 'the seller answered and sent again before the buyer booked');
select is(pg_temp.books('b2', '8', '3') || '; ' || pg_temp.stands('b2'), 'ok; A 8, left 0; B 8 in, 3 refused, 3 again, received; 8/0/0', 'the buyer books both parcels at once: 8 in, 3 refused');
do $do$ begin perform pg_temp.ordered('b3', '8'); perform pg_temp.ships('b3', '8'); perform pg_temp.takes('b3', 1, '{3}', true); end $do$;
select is(pg_temp.books('b3', '5', '3') || '; ' || pg_temp.stands('b3'), 'ok; A 5, left 3; B 5 in, 3 refused, 3 again, partly_received; 5/0/0', 'the refusal booked after the answer: the 3 are open at once');

-- ── refused a second time ───────────────────────────────────────────────────────────────────────────────
do $do$ begin perform pg_temp.refused_three('s'); perform pg_temp.ships('s', '3'); perform pg_temp.books('s', '2', '1'); end $do$;
select is(pg_temp.stands('s'), 'A 8, left 0; B 7 in, 4 refused, 3 again, received; 8/0/0', 'of the 3 sent again 1 is refused again');
select is(pg_temp.takes('s', 2, '{1}', true) || '; ' || pg_temp.stands('s'), 'ok; A 7, left 1; B 7 in, 4 refused, 4 again, partly_received; 7/0/0', 'taken back to be sent once more');
select is(pg_temp.ships('s', '1') || ' ' || pg_temp.books('s', '1') || '; ' || pg_temp.stands('s'), 'ok ok; A 8, left 0; B 8 in, 4 refused, 4 again, received; 8/0/0', 'and arrives: 8 and 8');

-- ── what cannot go again ────────────────────────────────────────────────────────────────────────────────
do $do$ begin perform pg_temp.ordered('x1', '8'); perform pg_temp.ships('x1', '5'); perform pg_temp.books('x1', '4', '1');
  perform pg_temp.must(pg_temp.as_user(1, (select format('select public.close_customer_order_rest_v1(%L, %L, %s, ''No more oak'', gen_random_uuid())::text', pg_temp.u(101), r.order_id, r.revision)
    from public.customer_order_revisions r where r.order_id = pg_temp.sales('x1') and r.status = 'confirmed' and r.superseded_at is null))); end $do$;
select is(pg_temp.as_user(1, format('select (public.stock_reversible_v1(%L, %L) #>> ''{0,may_go_again}'')', pg_temp.u(101), pg_temp.sold('x1', 1))) || '; ' || pg_temp.takes('x1', 1, '{1}', true) || '; ' || pg_temp.takes('x1', 1, '{1}', false),
  'false; ERR DKQ16 closed; ok', 'the rest of the order is closed: its goods come back, and are not sent again');
do $do$ begin perform pg_temp.ordered('x2', '8'); perform pg_temp.ships('x2', '6'); perform pg_temp.books('x2', '3', '3');
  perform pg_temp.must(pg_temp.as_user(2, (select format('select public.close_purchase_order_rest_v1(%L, %L, %s, ''Enough'', gen_random_uuid())::text', pg_temp.u(102), (o).id, (o).revision) from pg_temp.purchase('x2') o))); end $do$;
select is(pg_temp.takes('x2', 1, '{3}', true) || '; ' || (select trim_scale(l.replaced_quantity) || ', closed ' || ((pg_temp.purchase('x2')).closed_at is not null) from public.purchase_order_lines l where l.order_id = (pg_temp.purchase('x2')).id),
  'ok; 0, closed true', 'the buyer closed its order: it stays closed and takes nothing more');
-- goods that left with their invoice, while deliveries were switched off
do $do$ begin
  update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": false}' where id = pg_temp.u(101);
  perform pg_temp.ordered('n', '2'); perform pg_temp.bills('n');
  update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": true}' where id = pg_temp.u(101);
  insert into t select 'plain sale', m.id from public.stock_movements m where m.invoice_id = (select id from t where k = 'n invoice') and m.reason = 'sale';
end $do$;
create function pg_temp.returns(p_kind text, p_again jsonb) returns text language sql as $f$
  select pg_temp.as_user(1, format('select public.stock_return_v1(%L, gen_random_uuid(), gen_random_uuid(), %L, %L)::text', pg_temp.u(101), p_kind, jsonb_build_array(jsonb_build_object(
    'return_line_id', gen_random_uuid(), 'source_movement_id', (select id from t where k = 'plain sale'), 'location', pg_temp.main(), 'quantity', '1', 'again', p_again))))
$f$;
select is(pg_temp.returns('customer', 'true'), 'ERR DKG18 again', 'goods that left on no delivery have no order to be sent on');
select is(pg_temp.returns('customer', '"yes"') || '; ' || pg_temp.returns('correction', 'true'), 'ERR DKG07 again; ERR DKG07 again', 'the answer is yes or no, and only for goods a customer brings back');

-- ── the same request twice ──────────────────────────────────────────────────────────────────────────────
do $do$ begin perform pg_temp.ordered('q', '8'); perform pg_temp.ships('q', '8'); perform pg_temp.books('q', '5', '3'); end $do$;
select is(concat_ws('; ', pg_temp.takes('q', 1, '{3}', true, pg_temp.u(801), pg_temp.u(802)), pg_temp.takes('q', 1, '{3}', true, pg_temp.u(801), pg_temp.u(802)), left(pg_temp.takes('q', 1, '{3}', false, pg_temp.u(801), pg_temp.u(803)), 9), pg_temp.stands('q')),
  'ok; ok; ERR DKG16; A 5, left 3; B 5 in, 3 refused, 3 again, partly_received; 5/0/0', 'asked twice it is taken back once, and another answer to the same return is refused');

-- ── a change of the order while goods are open again ────────────────────────────────────────────────────
do $do$ begin perform pg_temp.refused_three('h'); end $do$;
create function pg_temp.wants(p_k text, p_qty text) returns text language sql as $f$
  select case when v like 'ERR%' then v else 'ok' end from (select pg_temp.as_user(2, format('select public.change_counterpart_v1(%L, %L, %s, %L, null, gen_random_uuid())::text', pg_temp.u(102), (select id from t where k = p_k), (o).revision,
    jsonb_build_array(jsonb_build_object('id', (select l.id from public.purchase_order_lines l where l.order_id = (o).id), 'quantity', p_qty)))) as v from pg_temp.purchase(p_k) o) x
$f$;
select is(pg_temp.wants('h', '4') || '; ' || pg_temp.wants('h', '5'), 'ERR DKQ19 line_1_received; ok', 'the buyer may ask for the 5 it kept, and for no less');

-- ── a line whose pieces the document names ──────────────────────────────────────────────────────────────
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable, tag_mode) values (pg_temp.u(425), pg_temp.u(101), 'Clock', 10000, true, 'piece', 'serial', true, 'per_unit');
do $do$ begin
  update public.workspaces set feature_flags = feature_flags || '{"stockTags": true}' where id = pg_temp.u(101);
  perform pg_temp.must(pg_temp.as_user(1, format('select public.stock_move_v1(%L, gen_random_uuid(), %L::jsonb, ''receipt'')::text', pg_temp.u(101), jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(425), 'quantity', '2', 'to', pg_temp.main(),
    'new_lot', '{"code": "K1", "total_cost_minor": 500}'::jsonb, 'units', '[{"tag": "E28068940000401561D6B001"}, {"tag": "E28068940000401561D6B002"}]'::jsonb,
    'from', (select l.id from public.stock_locations l where l.workspace_id = pg_temp.u(101) and l.kind = 'supplier' order by l.created_datetime limit 1))))));
  perform pg_temp.ordered('p', '2', 425);
end $do$;
-- how many pieces the document names as delivered
create function pg_temp.pieces(p_k text) returns bigint language sql as $f$
  select count(*) from jsonb_each(public.goods_delivery_tracking(pg_temp.u(101), 'order', pg_temp.sales(p_k))) j cross join lateral jsonb_array_elements(j.value) e where e ->> 'piece_id' is not null $f$;
-- both pieces leave, each named
create function pg_temp.names_both(p_k text) returns text language sql as $f$
  select case when v like 'ERR%' then v else 'ok' end from (select pg_temp.as_user(1, format('select public.deliver_goods_v1(%L, ''order'', %L, %L, gen_random_uuid())::text', pg_temp.u(101), pg_temp.sales(p_k),
    jsonb_build_array(jsonb_build_object('line_id', pg_temp.u(11), 'quantity', '2', 'picks', '[{"tag": "E28068940000401561D6B001"}, {"tag": "E28068940000401561D6B002"}]'::jsonb)))) as v) x
$f$;
select is(pg_temp.names_both('p') || ' ' || pg_temp.pieces('p'), 'ok 2', 'two clocks leave, each named');
-- only an invoice names the pieces of a line by itself; here the document is made to
alter function public.goods_delivery_source_lines(uuid, text, uuid) rename to goods_delivery_source_lines_kept;
create function public.goods_delivery_source_lines(p_workspace_id uuid, p_source_kind text, p_source_id uuid) returns jsonb language sql stable security definer set search_path = '' as $f$
  select jsonb_agg(jsonb_set(x, '{stock,units}', '[]')) from jsonb_array_elements(public.goods_delivery_source_lines_kept(p_workspace_id, p_source_kind, p_source_id)) x
$f$;
create function pg_temp.brings(p_k text, p_tags jsonb, p_parcel int default 1) returns text language sql as $f$
  select case when v like 'ERR%' then replace(v, pg_temp.u(11)::text, 'line') else 'ok' end from (select pg_temp.as_user(1, format('select public.stock_return_v1(%L, gen_random_uuid(), gen_random_uuid(), ''customer'', %L)::text', pg_temp.u(101), jsonb_build_array(jsonb_build_object(
    'return_line_id', gen_random_uuid(), 'source_movement_id', (pg_temp.sold(p_k, p_parcel))[1], 'location', pg_temp.main(), 'quantity', jsonb_array_length(p_tags)::text, 'again', true, 'units', p_tags)))) as v) x
$f$;
select is(pg_temp.brings('p', '[{"tag": "E28068940000401561D6B001"}]') || '; ' || pg_temp.brings('p', '[{"tag": "E28068940000401561D6B001"}, {"tag": "E28068940000401561D6B002"}]') || '; ' || pg_temp.pieces('p'),
  'ERR DKJ04 line; ok; 0', 'a line whose pieces the document names goes again whole or not at all');
select is(pg_temp.as_user(1, format('select (public.stock_reversible_v1(%L, %L) #>> ''{0,again_whole}'')', pg_temp.u(101), pg_temp.sold('p', 1))), 'true', 'which whoever takes them back reads beforehand');
create function pg_temp.back_of(n int, p_ws int, p_k text) returns text language sql as $f$
  select pg_temp.as_user(n, format('select string_agg(concat_ws('' '', x ->> ''again'', jsonb_array_length(x -> ''movements'')), '', '' order by x ->> ''again'') from jsonb_array_elements(public.goods_deliveries_back_v1(%L, %L)) x',
    pg_temp.u(p_ws), array(select x.delivery_id from public.interworkspace_deliveries x where x.order_id = (select id from t where k = p_k))))
$f$;
select is(pg_temp.back_of(1, 101, 'b3') || '; ' || pg_temp.back_of(1, 101, 'c1') || '; ' || left(pg_temp.back_of(3, 102, 'b3'), 9) || '; ' || left(pg_temp.back_of(2, 101, 'b3'), 9) || '; ' || coalesce(pg_temp.back_of(2, 102, 'b3'), 'nothing'),
  '3 1; 0 1; ERR DKN01; ERR DKN01; nothing', 'the page of the order reads what of each delivery is sent again; nobody without the right, and no other business');
drop function public.goods_delivery_source_lines(uuid, text, uuid);
alter function public.goods_delivery_source_lines_kept(uuid, text, uuid) rename to goods_delivery_source_lines;
select is(pg_temp.names_both('p') || ' ' || pg_temp.brings('p', '[{"tag": "E28068940000401561D6B002"}]', 2) || ' ' || pg_temp.pieces('p'), 'ok ok 1', 'sent again, and one of them is back: the document names the one the customer has');

-- ── a refusal before anything was told, and a line refused in full ──────────────────────────────────────
do $do$ begin perform pg_temp.ordered('untold', '8'); end $do$;
create function pg_temp.replaced(p_k text) returns text language sql as $f$
  select trim_scale(l.replaced_quantity)::text from public.purchase_order_lines l where l.order_id = (pg_temp.purchase(p_k)).id $f$;
select is(pg_temp.books('untold', '5', '1') || ' ' || pg_temp.replaced('untold'), 'ok 0', 'the supplier told no delivery: none of the refused goods come again by themselves');
select is(pg_temp.books('untold', '3') || '; ' || pg_temp.books('untold', '2') || '; ' || pg_temp.replaced('untold'), 'ERR DKX12 {"left": 2, "line_no": 1, "problem": "more_than_ordered"}; ok; 0', 'and no more is booked than was ordered');

insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, stockable) values (pg_temp.u(430), pg_temp.u(102), 'Another item', 100, true, 'piece', true);
do $do$ begin
  perform pg_temp.ordered('full', '3');
  if concat_ws(' ', pg_temp.ships('full', '3'), pg_temp.books('full', '0', '3'), pg_temp.takes('full', 1, '{3}', true), pg_temp.replaced('full')) <> 'ok ok ok 3' then raise exception 'setup'; end if;
end $do$;
-- the buyer asks for another line instead of the one of the order
create function pg_temp.asks_without(p_k text) returns text language sql as $f$
  select case when v like 'ERR%' then v else 'ok' end from (select pg_temp.as_user(2, format('select public.change_counterpart_v1(%L, %L, %s, %L, null, gen_random_uuid())::text', pg_temp.u(102), (select id from t where k = p_k), (o).revision,
    '[{"description": "Something else", "quantity": "1"}]')) as v from pg_temp.purchase(p_k) o) x
$f$;
select is(pg_temp.asks_without('full'), 'ERR DKQ19 line_1_received', 'a line refused in full is not asked away: receipts name it');
select is(pg_temp.wants('full', '2'), 'ok', 'its quantity may still change: the buyer kept none of it');
-- writes on the line as the change that waits is taken over: what is written, or the refusal
create function pg_temp.writes(p_k text, p_sql text) returns text language plpgsql as $f$
declare v_change uuid; v text := 'ok'; d text;
begin
  update public.interworkspace_changes c set applying_xact = pg_current_xact_id() where c.order_id = (select id from t where k = p_k) and c.side = 'buyer' and c.state = 'pending' returning c.id into v_change;
  if v_change is null then raise exception 'setup: no change waits'; end if;
  perform set_config('deskilo.interworkspace_change', v_change::text, true);
  begin
    execute format(p_sql, (select l.id from public.purchase_order_lines l where l.order_id = (pg_temp.purchase(p_k)).id));
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || ' ' || d;
  end;
  perform set_config('deskilo.interworkspace_change', '', true);
  return v;
end $f$;
select is(concat_ws('; ', pg_temp.writes('full', format('update public.purchase_order_lines set service_id = %L where id = %%L', pg_temp.u(430))), pg_temp.writes('full', 'update public.purchase_order_lines set description = ''Other'' where id = %L'),
  pg_temp.writes('full', 'update public.purchase_order_lines set unit = ''kg'' where id = %L'), pg_temp.writes('full', 'delete from public.purchase_order_lines where id = %L')),
  concat_ws('; ', 'ERR DKQ19 {"line": 1, "reason": "received"}', 'ERR DKQ19 {"line": 1, "reason": "received"}', 'ERR DKQ19 {"line": 1, "reason": "received"}', 'ERR DKQ19 {"line": 1, "reason": "received"}'),
  'it does not become another item, description or unit, and is not deleted');
select is(pg_temp.writes('full', 'update public.purchase_order_lines set quantity = 2 where id = %L') || ' ' || (select trim_scale(l.quantity) from public.purchase_order_lines l where l.order_id = (pg_temp.purchase('full')).id), 'ok 3', 'its quantity is written');

-- ── the buyer of an order that is not linked ────────────────────────────────────────────────────────────
create function pg_temp.own(p_k text) returns public.purchase_orders language sql stable as $f$ select o from public.purchase_orders o where o.id = (select id from t where k = p_k) $f$;
-- a sent purchase order of 8 chairs
create function pg_temp.buys(p_k text) returns void language sql as $f$
  insert into t select p_k, (pg_temp.must(pg_temp.as_user(4, format('select public.save_purchase_order_v1(p_workspace_id => %L, p_request_id => gen_random_uuid(), p_expected_revision => 0, p_payload => %L)::text', pg_temp.u(104),
    jsonb_build_object('supplier_id', pg_temp.u(404), 'currency', 'EUR', 'lines', jsonb_build_array(jsonb_build_object('description', 'Chair', 'service_id', pg_temp.u(431), 'quantity', 8, 'unit_price_cents', 100)))))) ->> 'id')::uuid;
  select pg_temp.must(pg_temp.as_user(4, format('select public.mark_purchase_order_sent_v1(%L, %L, 1, gen_random_uuid())::text', pg_temp.u(104), (select id from t where k = p_k))))
$f$;
create function pg_temp.takes_in(p_k text, p_accepted text, p_refused text, p_more jsonb default '{}') returns text language sql as $f$
  select case when v like 'ERR%' then v else 'ok' end from (select pg_temp.as_user(4, format('select public.record_purchase_order_receipt_v1(%L, %L, %s, %L, %L, '''', gen_random_uuid())::text', pg_temp.u(104), (o).id, (o).revision, public.workspace_today(pg_temp.u(104)),
    jsonb_build_array(jsonb_build_object('line_no', 1, 'quantity', p_accepted, 'rejected_quantity', p_refused, 'rejection_reason', 'Scratched') || p_more))) as v from pg_temp.own(p_k) o) x
$f$;
-- ── the seller closes the rest while the refused goods are still to go again ─────────────────────────────
-- the order at the buyer, whether its rest was never delivered or came back: what is ordered, accepted and open, the state, what the
-- seller asks of it and why, and how the two orders stand to each other
create function pg_temp.at_buyer(p_k text) returns text language sql as $f$
  select format('%s ordered, %s accepted, %s open; %s; asked %s; %s', trim_scale(l.quantity), trim_scale(l.received_quantity),
      trim_scale(l.quantity - l.received_quantity - l.rejected_quantity + l.replaced_quantity), pg_temp.both(p_k),
      coalesce((select string_agg(concat_ws(' ', c.kind, c.state, nullif(c.refusal, ''), c.reason, c.payload #>> '{lines,0,quantity}'), ', ' order by c.number)
        from public.interworkspace_changes c where c.order_id = (select id from t where k = p_k) and c.side = 'seller'), 'nothing'),
      split_part(pg_temp.stands(p_k), '; ', 3))
    from public.purchase_order_lines l where l.order_id = (pg_temp.purchase(p_k)).id and l.line_no = 1
$f$;
do $do$ begin perform pg_temp.ordered('n1', '8'); perform pg_temp.ships('n1', '5'); perform pg_temp.books('n1', '5'); perform pg_temp.refused_three('n2'); end $do$;
select is(pg_temp.at_buyer('n2'), pg_temp.at_buyer('n1'), '3 of 8 refused and to go again read at the buyer as 3 never delivered');
select is(left(pg_temp.closes('n1'), 3) || ' ' || left(pg_temp.closes('n2'), 3), '{"o {"o', 'the seller closes the rest of both');
select is(pg_temp.at_buyer('n1'), '8 ordered, 5 accepted, 3 open; confirmed, partly_received, pending_buyer; asked revise pending No good ones left 5; 5/0/0',
  'the rest that was never delivered: the buyer has 3 open and is asked to go down to 5');
select is(pg_temp.at_buyer('n2'), pg_temp.at_buyer('n1'), 'and the goods that were to go again leave the buyer with the same order and the same question');
select is(pg_temp.agrees('n1') || '; ' || pg_temp.at_buyer('n1'), 'applied; 5 ordered, 5 accepted, 0 open; confirmed, received, in_sync; asked revise applied No good ones left 5; 5/0/0',
  'the buyer agrees and its order is finished');
select is(pg_temp.agrees('n2') || '; ' || pg_temp.at_buyer('n2'), 'applied; ' || pg_temp.at_buyer('n1'), 'and so it is where the goods were refused');
-- a buyer that does not answer and closes its own rest instead
create function pg_temp.buyer_closes(p_k text) returns text language sql as $f$
  select left(pg_temp.as_user(2, format('select public.close_purchase_order_rest_v1(%L, %L, %s, ''Enough'', gen_random_uuid())::text', pg_temp.u(102), (o).id, (o).revision)), 40) from pg_temp.purchase(p_k) o
$f$;
do $do$ begin perform pg_temp.ordered('n3', '8'); perform pg_temp.ships('n3', '5'); perform pg_temp.books('n3', '5'); perform pg_temp.refused_three('n4');
  perform pg_temp.closes('n3'), pg_temp.closes('n4'); end $do$;
select is((select string_agg(left(pg_temp.buyer_closes(k), 3), ' ' order by k) from unnest(array['n3', 'n4']) k), '{"i {"i', 'a buyer that does not answer closes its own rest, in both');
select is((select string_agg((select (o.closed_at is not null)::text from pg_temp.purchase(k) o), ' ' order by k) from unnest(array['n3', 'n4']) k), 'true true', 'and is done as well');
select is(pg_temp.at_buyer('n4'), pg_temp.at_buyer('n3'), 'and its order reads the same');
create function pg_temp.again(n int, p_ws int, p_order uuid, p_qty text, p_request uuid default gen_random_uuid(), p_line int default 1) returns text language sql as $f$
  select case when v like 'ERR%' then v else 'ok' end from (select pg_temp.as_user(n, format('select public.purchase_order_goods_again_v1(%L, %L, %s, %s, %L)::text', pg_temp.u(p_ws), p_order, p_line, p_qty, p_request)) as v) x
$f$;
-- accepted, refused, sent again, the state, the revision and what the stock expects
create function pg_temp.shows(p_k text) returns text language sql as $f$
  select format('%s in, %s refused, %s again, %s, revision %s, %s expected', l ->> 'received_quantity', l ->> 'rejected_quantity', l ->> 'replaced_quantity', j ->> 'state', j ->> 'revision',
      coalesce((select trim_scale(s.on_order) from public.stock_outlook(pg_temp.u(104)) s where s.item_id = pg_temp.u(431)), 0))
    from (select j, j #> '{lines,0}' as l from public.purchase_order_json((select id from t where k = p_k)) j) x
$f$;
do $do$ begin perform pg_temp.buys('u'); perform pg_temp.takes_in('u', '5', '3'); end $do$;
select is(pg_temp.shows('u'), '5 in, 3 refused, 0 again, received, revision 3, 0 expected', 'refused without a word: closed, as before');
select is(pg_temp.again(4, 104, (select id from t where k = 'u'), '3', pg_temp.u(811)) || ' ' || pg_temp.again(4, 104, (select id from t where k = 'u'), '3', pg_temp.u(811)) || '; ' || pg_temp.shows('u'),
  'ok ok; 5 in, 3 refused, 3 again, partly_received, revision 4, 3 expected', 'the buyer says that 3 others come, twice with one request: said once, and the stock expects them');
select is(left(pg_temp.again(4, 104, (select id from t where k = 'u'), '2', pg_temp.u(811)), 9), 'ERR DKG30', 'the same request with another figure is refused');
select is(pg_temp.again(4, 104, (select id from t where k = 'u'), '0') || '; ' || pg_temp.shows('u'), 'ok; 5 in, 3 refused, 0 again, received, revision 5, 0 expected', 'and takes it back');
select is(pg_temp.again(4, 104, (select id from t where k = 'u'), '4'), 'ERR DKX12 {"left": 3, "line_no": 1, "problem": "more_than_refused"}', 'no more than was refused');
select is(pg_temp.again(4, 104, (select id from t where k = 'u'), '3') || ' ' || pg_temp.takes_in('u', '2', '0') || ' ' || pg_temp.again(4, 104, (select id from t where k = 'u'), '1'),
  'ok ok ERR DKX12 {"left": 2, "line_no": 1, "problem": "came_again"}', 'and no less than already arrived in their place');
select is(pg_temp.takes_in('u', '1', '0') || '; ' || pg_temp.shows('u'), 'ok; 8 in, 3 refused, 3 again, received, revision 8, 0 expected', 'the last one arrives: 8 accepted');
do $do$ begin perform pg_temp.buys('v'); end $do$;
select is(pg_temp.takes_in('v', '5', '3', '{"again": true}') || '; ' || pg_temp.shows('v'), 'ok; 5 in, 3 refused, 3 again, partly_received, revision 3, 3 expected', 'said with the receipt itself');
select is(left(pg_temp.takes_in('v', '3', '1', '{"again": true}'), 9), 'ERR DKX12', 'a delivery brings no more than is open, even when others are to come');
do $do$ begin perform pg_temp.must(pg_temp.as_user(4, (select format('select public.close_purchase_order_rest_v1(%L, %L, %s, ''Enough'', gen_random_uuid())::text', pg_temp.u(104), (o).id, (o).revision) from pg_temp.own('v') o))); end $do$;
select is(pg_temp.again(4, 104, (select id from t where k = 'v'), '1'), 'ERR DKG32 {"reason": "closed"}', 'nothing comes again on a closed order');
select is(pg_temp.again(2, 102, (pg_temp.purchase('q')).id, '1') || '; ' || pg_temp.books('q', '1', '1', '{"again": true}'), 'ERR DKG32 {"reason": "linked"}; ERR DKG32 {"reason": "linked"}', 'on a linked order the supplier says it');
select is(left(pg_temp.again(3, 102, (pg_temp.purchase('q')).id, '1'), 9) || '; ' || pg_temp.again(4, 104, (pg_temp.purchase('q')).id, '1'), 'ERR 42501; ERR DKG32 {"reason": "unknown"}',
  'neither somebody without the right nor another business');

-- ── orders in which a return and a receipt missed each other ────────────────────────────────────────────
-- as they stood before the return waited for the receipt: 3 refused and taken back to go again, and the buyer's order complete
create temp table missed_before as select k, null::text as was from unnest(array['w1', 'w2']) k;
do $do$ begin perform pg_temp.refused_three('w1'), pg_temp.refused_three('w2'); perform pg_temp.buyer_closes('w2'); end $do$;
update missed_before set was = pg_temp.at_buyer(k);
update public.purchase_order_lines l set replaced_quantity = 0 where l.order_id = (pg_temp.purchase('w1')).id;
update public.purchase_orders p set state = 'received' where p.id = (pg_temp.purchase('w1')).id;
select isnt(pg_temp.at_buyer('w1'), (select was from missed_before where k = 'w1'), 'the buyer''s order reads complete although 3 are still to come');
create temp table others_before as select p.id, to_jsonb(p) as o, (select jsonb_agg(to_jsonb(l) order by l.id) from public.purchase_order_lines l where l.order_id = p.id) as lines
  from public.purchase_orders p where p.id <> (pg_temp.purchase('w1')).id;
do $do$
begin
  perform public.interworkspace_replaced_settle(o) from public.interworkspace_orders o where public.interworkspace_tells(o);
end $do$;
select is(pg_temp.at_buyer('w1'), (select was from missed_before where k = 'w1'), 'put right once, the 3 are open again');
select is(pg_temp.at_buyer('w2'), (select was from missed_before where k = 'w2'), 'an order whose rest the buyer closed stays closed');
select is((select count(*) from others_before b join public.purchase_orders p on p.id = b.id
            where to_jsonb(p) <> b.o or (select jsonb_agg(to_jsonb(l) order by l.id) from public.purchase_order_lines l where l.order_id = p.id) is distinct from b.lines),
  0::bigint, 'and no other order changes');

select * from finish();
rollback;
