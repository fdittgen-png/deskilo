-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Cancelling a credit note says where its goods are: out again, or here and open on their delivery. Two linked businesses and
-- orders between them; after every step the shelf and the customer are together what was bought, and the stock is worth its
-- cost (pg_temp.good). Rolled back.
begin;
select plan(33);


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
create function pg_temp.order_of(p_k text) returns uuid language sql stable as $f$ select coalesce((select o.sales_order_id from public.interworkspace_orders o where o.id = t.id), t.id) from t where t.k = p_k $f$;
create function pg_temp.closes(p_k text) returns text language sql as $f$
  select left(pg_temp.as_user(1, format('select public.close_customer_order_rest_v1(%L, %L, %s, ''No good ones left'', gen_random_uuid())::text', pg_temp.u(101), r.order_id, r.revision)), 20)
    from public.customer_order_revisions r where r.order_id = pg_temp.order_of(p_k) and r.status = 'confirmed' and r.superseded_at is null
$f$;
-- 900 of each are bought at 2.50: what is not on the shelf is with a customer, and the shelf is worth its cost
create function pg_temp.good() returns text language sql as $f$
  select coalesce(string_agg(format('%s: %s here, %s out, worth %s', x.n, x.here, x.away, x.worth), '; ') filter (where x.here + x.away <> 900 or x.worth <> x.here * 250), 'good')
    from (select n, pg_temp.on_hand(n)::numeric as here,
                 (select coalesce(sum(case when t.kind = 'customer' then m.quantity else 0 end - case when f.kind = 'customer' then m.quantity else 0 end), 0)
                    from public.stock_movements m join public.stock_locations t on t.id = m.to_location_id join public.stock_locations f on f.id = m.from_location_id
                   where m.item_id = pg_temp.u(n)) as away,
                 (select round(sum(case when t.id = pg_temp.main() then m.quantity * m.unit_cost else 0 end - case when f.id = pg_temp.main() then m.quantity * m.unit_cost else 0 end))
                    from public.stock_movements m join public.stock_locations t on t.id = m.to_location_id join public.stock_locations f on f.id = m.from_location_id
                   where m.item_id = pg_temp.u(n)) as worth
            from unnest(array[421, 422, 423]) n) x
$f$;
-- the goods of a note, each line answered with this word
create function pg_temp.says(p_name text, p_word text) returns jsonb language sql as $f$
  select coalesce(jsonb_agg(jsonb_build_object('line_id', l #>> '{commercial,line_id}', 'goods', p_word)), '[]') from public.invoices i, jsonb_array_elements(i.lines) l where i.id = (select id from t where k = p_name)
$f$;
-- a document cancelled with this answer by this person: ok, or the refusal
create function pg_temp.undo(p_name text, p_goods jsonb, p_who int default 1) returns text language sql as $f$
  select case when x like '{%' then 'ok' else left(x, 70) end from (select pg_temp.as_user(p_who, format('select public.request_invoice_void_v1(%L, gen_random_uuid(), '''', %L)::text', (select id from t where k = p_name), p_goods)) as x) y
$f$;
-- what the question shows: quantity, place, sent again or not, the closed order
create function pg_temp.asks(p_name text) returns text language sql as $f$
  select coalesce(string_agg(concat_ws(' ', x ->> 'quantity', x ->> 'unit', case when x ->> 'place' <> '' then 'placed' end, case when (x ->> 'may_go_again')::boolean then 'again' else 'not again' end, case when x ? 'closed_order' then 'closed' end), ', '), 'nothing')
    from jsonb_array_elements(pg_temp.must(pg_temp.as_user(1, format('select public.credit_note_goods_v1(%L, %L)::text', pg_temp.u(101), (select id from t where k = p_name))))) x
$f$;
-- the goods the order has with its customer, and what is left to send
create function pg_temp.at(p_k text) returns text language sql as $f$
  select format('%s out, %s left, %s', (select trim_scale(coalesce(sum(case when t.kind = 'customer' then m.quantity else 0 end - case when f.kind = 'customer' then m.quantity else 0 end), 0))
     from public.stock_movements m join public.stock_locations t on t.id = m.to_location_id join public.stock_locations f on f.id = m.from_location_id
    where public.goods_first_left(pg_temp.u(101), m.id) in (select gm.movement_id from public.goods_deliveries d join public.goods_delivery_lines l on l.delivery_id = d.id
      join public.goods_delivery_movements gm on gm.delivery_line_id = l.id where d.source_id = pg_temp.order_of(p_k))),
    (select trim_scale(sum(g.quantity_left)) from public.order_goods_left(pg_temp.order_of(p_k)) g), pg_temp.good())
$f$;
-- 5 of 8 sent, the rest closed, the 5 invoiced and 2 of them credited and back
create function pg_temp.closed(p_k text) returns void language plpgsql as $f$
begin
  perform pg_temp.ordered(p_k, '8'); perform pg_temp.ships(p_k, '5');
  perform pg_temp.closes(p_k); perform pg_temp.bills(p_k); perform pg_temp.credits(p_k, p_k || ' note', '2');
end $f$;
-- 5 sent, invoiced, 2 credited and back
create function pg_temp.sent(p_k text) returns void language plpgsql as $f$
begin
  perform pg_temp.ordered(p_k, '5'); perform pg_temp.ships(p_k, '5'); perform pg_temp.bills(p_k); perform pg_temp.credits(p_k, p_k || ' note', '2');
end $f$;

-- ── a sent order ──
do $do$ begin perform pg_temp.sent(k) from unnest(array['gone', 'here', 'none']) k; end $do$;
select is(pg_temp.asks('gone note') || '; ' || pg_temp.at('gone'), '2 piece placed again; 3 out, 0 left, good', 'the question names what came in, where it lies and that it can be sent again');
select is(pg_temp.undo('gone note', '[]') || '; ' || pg_temp.undo('gone note', pg_temp.says('gone note', 'back')) || '; ' || pg_temp.undo('gone invoice', pg_temp.says('gone invoice', 'here')),
  'ERR DKI04 {"reason": "goods_unanswered"}; ERR DKI04 {"reason": "goods_unanswered"}; ERR DKI04 {"reason": "goods_unanswered"}', 'a missing answer and the words of an invoice are refused on a note');
select is(pg_temp.undo('gone note', pg_temp.says('gone note', 'gone')) || '; ' || pg_temp.at('gone'), 'ok; 5 out, 0 left, good', 'went out again: the customer has all five');
select is(pg_temp.undo('here note', pg_temp.says('here note', 'here')) || '; ' || pg_temp.at('here'), 'ok; 3 out, 2 left, good', 'stay here: nothing moves and two can be sent');
select is(pg_temp.ships('here', '3') || '; ' || pg_temp.ships('here', '2') || '; ' || pg_temp.at('here'), 'ERR DKJ03 line:2; ok; 5 out, 0 left, good', 'two are sent, not three');
select is(pg_temp.undo('none note', null) || '; ' || pg_temp.at('none'), 'ok; 3 out, 0 left, good', 'an app of before sends no answer: as before');

-- ── credited anew ──
do $do$ begin perform pg_temp.credits('gone', 'gone two', '2'); end $do$;
select is(pg_temp.at('gone') || '; ' || pg_temp.asks('gone two'), '3 out, 0 left, good; 2 piece placed again', 'after they went out a new credit note brings them in');
select is(pg_temp.undo('gone two', pg_temp.says('gone two', 'here')) || '; ' || pg_temp.at('gone'), 'ok; 3 out, 2 left, good', 'and that note cancelled: they stay and can be sent');
do $do$ begin perform pg_temp.credits('gone', 'gone three', '2'); end $do$;
select is(pg_temp.at('gone') || '; ' || pg_temp.asks('gone three'), '3 out, 0 left, good; nothing', 'credited anew after they stayed: off the order, and nothing moves');
select is(pg_temp.undo('gone three', '[]') || '; ' || pg_temp.at('gone'), 'ok; 3 out, 2 left, good', 'goods marked before the note are open again by themselves');

-- ── a closed order ──
do $do$ begin perform pg_temp.closed(k) from unnest(array['c here', 'c gone', 'c none']) k; end $do$;
select is(pg_temp.asks('c here note'), '2 piece placed again closed', 'the question says that the order is closed');
select is(pg_temp.undo('c here note', pg_temp.says('c here note', 'here')) || '; ' || pg_temp.at('c here'), 'ok; 3 out, 2 left, good', 'stay here opens it: only the two are open, not the three that were closed');
select is((select string_agg(e.kind, ' ' order by e.at, e.rank) || ', ' || max(e.reason) from public.customer_orders o, public.customer_order_events(o) e where o.id = pg_temp.order_of('c here') and e.kind in ('closed', 'reopened', 'amended')),
  'closed reopened, No good ones left', 'its history tells the closing, the reason and the opening');
select is(pg_temp.stands('c here'), 'A 3, left 2; B 0 in, 0 refused, 0 again, sent; 3/3/3', 'the linked business sees two of five back');
select is(pg_temp.ships('c here', '3') || '; ' || pg_temp.ships('c here', '2') || '; ' || pg_temp.at('c here'), 'ERR DKJ03 line:2; ok; 5 out, 0 left, good', 'and they are sent');
select is((select string_agg(pg_temp.undo(k || ' note', case when k = 'c gone' then pg_temp.says(k || ' note', 'gone') end) || ' ' || pg_temp.at(k) || ' ' || (select (o.closed_at is not null)::text from public.customer_orders o where o.id = pg_temp.order_of(k)) || ' ' || pg_temp.ships(k, '1'), '; ' order by k) from unnest(array['c gone', 'c none']) k),
  'ok 5 out, 0 left, good true ERR DKJ03 line:0; ok 3 out, 0 left, good true ERR DKJ03 line:0', 'with gone and without an answer it stays closed');

-- ── a line sent in parcels, and an item made of others ──
do $do$ begin perform pg_temp.ordered('many', '5'); perform pg_temp.ships('many', '3'); perform pg_temp.ships('many', '2'); perform pg_temp.bills('many'); perform pg_temp.credits('many', 'many note', '4'); end $do$;
select is(pg_temp.asks('many note') || '; ' || pg_temp.undo('many note', pg_temp.says('many note', 'here')) || '; ' || pg_temp.at('many'), '4 piece placed again; ok; 1 out, 4 left, good', 'sent in two parcels, the four that came back out of both can be sent');
select is(pg_temp.ships('many', '5') || '; ' || pg_temp.ships('many', '4') || '; ' || pg_temp.at('many'), 'ERR DKJ03 line:4; ok; 5 out, 0 left, good', 'and they are sent, not one more');
do $do$ begin perform pg_temp.ordered('lamp', '3', 424); perform pg_temp.ships('lamp', '3'); perform pg_temp.bills('lamp'); perform pg_temp.credits('lamp', 'lamp note', '1'); end $do$;
select is(pg_temp.asks('lamp note') || '; ' || pg_temp.at('lamp') || '; ' || pg_temp.undo('lamp note', pg_temp.says('lamp note', 'here')) || '; ' || pg_temp.at('lamp'),
  '1 piece placed again; 6 out, 0 left, good; ok; 6 out, 1 left, good', 'an item made of three pieces stays as one: one lamp is open, and none of its parts moved');
select is(pg_temp.ships('lamp', '1') || '; ' || pg_temp.at('lamp'), 'ok; 9 out, 0 left, good', 'and it is sent with all its parts');

-- ── what a linked business hears of an order that is opened again ──
-- its order and the row between the two, without who touched them last, and how many events it has
create function pg_temp.told(p_k text) returns jsonb language sql as $f$
  select jsonb_build_object('between', to_jsonb(r) - array['modified_by_user', 'modified_datetime'], 'purchase', to_jsonb(p) - array['modified_by_user', 'modified_datetime'],
      'events', (select count(*) from public.events e where e.workspace_id = pg_temp.u(102)))
    from pg_temp.row_of(p_k) r, pg_temp.purchase(p_k) p
$f$;
do $do$ begin perform pg_temp.closed('told'); end $do$;
create temp table heard as select pg_temp.told('told') as before, pg_temp.stands('told') as stood;
select is((select stood from heard) || ' | ' || pg_temp.undo('told note', pg_temp.says('told note', 'here')) || ' | ' || pg_temp.stands('told'),
  'A 5, left 0; B 0 in, 0 refused, 0 again, sent; 3/3/3 | ok | A 3, left 2; B 0 in, 0 refused, 0 again, sent; 3/3/3', 'the linked business sees three of five on the way, before the order is opened again and after');
select is(pg_temp.told('told'), (select before from heard), 'and is asked nothing: its order, its terms and its events are what they were');

-- ── closed and opened, then closed or cancelled by hand ──
create function pg_temp.drops(p_k text) returns text language sql as $f$
  select left(pg_temp.as_user(1, format('select public.cancel_customer_order_v1(%L, %L, ''Not wanted'')::text', pg_temp.u(101), pg_temp.order_of(p_k))), 60)
$f$;
create function pg_temp.story(p_k text) returns text language sql as $f$
  select string_agg(e.kind, ' ' order by e.at, e.rank) from public.customer_orders o, public.customer_order_events(o) e where o.id = pg_temp.order_of(p_k) and e.kind in ('closed', 'reopened', 'cancelled')
$f$;
select is(pg_temp.closes('told') || '; ' || pg_temp.drops('told') || '; ' || pg_temp.at('told') || '; ' || pg_temp.story('told'), 'ERR DKQ16 invoiced; ERR DKQ03; 3 out, 2 left, good; closed reopened',
  'opened again it is an invoiced order like any other: neither closed nor cancelled by hand, its goods are sent or credited');
select is(pg_temp.ships('told', '2') || '; ' || pg_temp.stands('told') || '; ' || pg_temp.good(), 'ok; A 5, left 0; B 0 in, 0 refused, 0 again, sent; 5/5/5; good', 'once they are sent the linked business sees all five');

-- ── what cannot be sent again ──
do $do$ begin perform pg_temp.sent('taken'); perform pg_temp.books('taken', '5'); end $do$;
select is(pg_temp.asks('taken note') || '; ' || pg_temp.undo('taken note', pg_temp.says('taken note', 'here')) || '; ' || pg_temp.at('taken'), '2 piece placed not again; ok; 3 out, 0 left, good', 'goods the buyer accepted stay here and are not open');

-- ── rights ──
do $do$ begin perform pg_temp.sent('who'); end $do$;
select is(left(pg_temp.undo('who note', pg_temp.says('who note', 'here'), 2), 9) || '; ' || left(pg_temp.as_user(2, format('select public.credit_note_goods_v1(%L, %L)::text', pg_temp.u(101), (select id from t where k = 'who note'))), 4) || '; ' || pg_temp.at('who'),
  'ERR DKK28; ERR ; 3 out, 0 left, good', 'another business neither reads nor cancels');

insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values (pg_temp.u(206), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '2026-01-01');
select is(left(pg_temp.undo('who note', pg_temp.says('who note', 'here'), 4), 9) || '; ' || left(pg_temp.as_user(4, format('select public.credit_note_goods_v1(%L, %L)::text', pg_temp.u(101), (select id from t where k = 'who note'))), 9) || '; ' || pg_temp.at('who')
  || '; ' || (select i.voided_at is null from public.invoices i where i.id = (select id from t where k = 'who note')), 'ERR DKN01; ERR DKN01; 3 out, 0 left, good; true', 'nor does a member of the business who may not issue invoices');

-- ── a recorded return takes one change ──
create function pg_temp.writes(p_set text, p_on boolean default false) returns text language plpgsql as $f$
begin
  perform set_config('deskilo.goods_go_again', case when p_on then 'on' else 'off' end, true);
  execute 'update public.stock_reversals r set ' || p_set || ' where r.return_id = md5(''invoice_credit_return:'' || (select id from t where k = ''who note'')::text)::uuid';
  return 'written';
exception when others then return sqlstate;
end $f$;
select is(pg_temp.writes('goods_again = true'), 'DKG08', 'the mark outside its function is refused');
select is((select string_agg(pg_temp.writes(s, true), ' ') from unnest(array['quantity = 1', 'goods_again = false', 'goods_again = true, note = ''x''']) s), 'DKG08 DKG08 DKG08', 'and so is every other column and value');
do $do$ begin perform set_config('deskilo.goods_go_again', 'off', true); perform public.stock_reversals_go_again(pg_temp.u(101), array(select r.id from public.stock_reversals r where r.return_id = md5('invoice_credit_return:' || (select id from t where k = 'who note')::text)::uuid)); end $do$;
select is((select bool_and(r.goods_again)::text from public.stock_reversals r where r.return_id = md5('invoice_credit_return:' || (select id from t where k = 'who note')::text)::uuid)
  || ' ' || pg_temp.writes('goods_again = false', true) || ' ' || pg_temp.writes('goods_again = null', true), 'true DKG08 DKG08', 'the function marks, and nobody takes the mark back');
-- one return for each word: said to go again, said to stay, nothing said
do $do$ begin perform pg_temp.ordered('three', '5'); perform pg_temp.ships('three', '5'); perform pg_temp.takes('three', 1, '{1}', x) from unnest(array[true, false, null]) x; end $do$;
create function pg_temp.tries(p_from boolean, p_do text, p_on boolean) returns text language plpgsql as $f$
declare n int;
begin
  perform set_config('deskilo.goods_go_again', case when p_on then 'on' else 'off' end, true);
  execute format(p_do, format('public.stock_reversals r'), format('r.source_movement_id = %L and r.goods_again is not distinct from %L', (pg_temp.sold('three', 1))[1], p_from));
  get diagnostics n = row_count;
  return n || ' written';
exception when others then return sqlstate;
end $f$;
select is((select string_agg(x.name || ': ' || pg_temp.tries(x.old, x.act, x.allowed), ', ' order by x.n) from (values
    (1, 'true to false', true, 'update %s set goods_again = false where %s', true), (2, 'true to nothing', true, 'update %s set goods_again = null where %s', true),
    (3, 'nothing to false', null, 'update %s set goods_again = false where %s', true), (4, 'false to true', false, 'update %s set goods_again = true where %s', true),
    (5, 'false to nothing', false, 'update %s set goods_again = null where %s', true), (6, 'another column', null, 'update %s set quantity = 2 where %s', true),
    (7, 'another column beside it', null, 'update %s set goods_again = true, quantity = 2 where %s', true), (8, 'removed', null, 'delete from %s where %s', true),
    (9, 'nothing to true by anybody else', null, 'update %s set goods_again = true where %s', false), (10, 'nothing to true', null, 'update %s set goods_again = true where %s', true)) x(n, name, old, act, allowed)),
  'true to false: DKG08, true to nothing: DKG08, nothing to false: DKG08, false to true: DKG08, false to nothing: DKG08, another column: DKG08, another column beside it: DKG08, removed: DKG08, nothing to true by anybody else: DKG08, nothing to true: 1 written',
  'of all changes of a recorded return one is taken, and only while its function says so');
do $do$ begin perform set_config('deskilo.goods_go_again', '', true); perform public.stock_reversals_go_again(pg_temp.u(101), '{}'); end $do$;
select is(current_setting('deskilo.goods_go_again'), 'off', 'the function closes the door behind it');
create function pg_temp.removes() returns text language plpgsql as $f$
begin delete from public.stock_reversals; return 'removed'; exception when others then return sqlstate; end $f$;
select is(pg_temp.removes() || ' ' || has_function_privilege('authenticated', 'public.stock_reversals_go_again(uuid, uuid[])', 'execute'), 'DKG08 false', 'no row is removed, and no app calls the function');
select * from finish();
rollback;
