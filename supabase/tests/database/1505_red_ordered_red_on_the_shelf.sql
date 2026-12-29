-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Red ordered, red shipped, red on the shelf: a line of a purchase order names its variant, the linked seller's draft has the
-- seller's own, the shipment names it, and the receipt puts that one on the shelf. Also: a variant of another item is refused,
-- an app that does not know the field erases nothing, and what no code names is asked. Rolled back.
begin;
select plan(59);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8055-%s', lpad((n + 509500000)::text, 12, '0'))::uuid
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
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'variant-' || n || '@deskilo.test', '',
       now(), now(), now() from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, vat_id, legal_id, street, city, postal_code, address,
                               role_permissions, feature_flags)
select pg_temp.u(w), t, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(o), 'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
       '4 avenue de Castelnau, 34120 Pézenas', '{"admin": ["issueInvoices"], "member": []}',
       '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "customerQuotes": true, "salesOrders": true, "purchases": true,
         "supplyExpenses": true, "purchaseOrders": true, "stockManagement": true, "stockReceiving": true, "interWorkspaceOrders": true, "goodsDelivery": true, "stockReturns": true, "invoiceCreditNotes": true}'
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
-- the buyer's shirt in red and blue, with a code for each; the seller's shirt in its own words. A hat has one code for all
-- colours, a scarf has a code for blue only.
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(431), pg_temp.u(102), 'Shirt', 3000, true, 'piece', 'none', true), (pg_temp.u(433), pg_temp.u(102), 'Hat', 900, true, 'piece', 'none', true),
  (pg_temp.u(435), pg_temp.u(102), 'Scarf', 900, true, 'piece', 'none', true),
  (pg_temp.u(421), pg_temp.u(101), 'Polo', 900, true, 'piece', 'none', true), (pg_temp.u(423), pg_temp.u(101), 'Cap', 900, true, 'piece', 'none', true);
insert into public.item_variants (id, workspace_id, item_id, canonical, active) values
  (pg_temp.u(441), pg_temp.u(102), pg_temp.u(431), 'red', true), (pg_temp.u(442), pg_temp.u(102), pg_temp.u(431), 'blue', true),
  (pg_temp.u(443), pg_temp.u(102), pg_temp.u(433), 'red', true), (pg_temp.u(445), pg_temp.u(102), pg_temp.u(435), 'red', true),
  (pg_temp.u(446), pg_temp.u(102), pg_temp.u(435), 'blue', true),
  (pg_temp.u(451), pg_temp.u(101), pg_temp.u(421), 'red', true), (pg_temp.u(452), pg_temp.u(101), pg_temp.u(421), 'blue', true),
  (pg_temp.u(453), pg_temp.u(101), pg_temp.u(423), 'red', true);
insert into public.item_dimensions (id, workspace_id, name) values (pg_temp.u(471), pg_temp.u(102), 'Colour');
insert into public.item_dimension_values (id, workspace_id, dimension_id, label) values
  (pg_temp.u(481), pg_temp.u(102), pg_temp.u(471), 'Red'), (pg_temp.u(482), pg_temp.u(102), pg_temp.u(471), 'Blue');
insert into public.item_dimensions (id, workspace_id, name) values (pg_temp.u(473), pg_temp.u(101), 'Colour');
insert into public.item_dimension_values (id, workspace_id, dimension_id, label) values (pg_temp.u(483), pg_temp.u(101), pg_temp.u(473), 'Red'), (pg_temp.u(484), pg_temp.u(101), pg_temp.u(473), 'Blue');
insert into public.item_variant_values (workspace_id, variant_id, dimension_id, value_id) values (pg_temp.u(101), pg_temp.u(451), pg_temp.u(473), pg_temp.u(483)), (pg_temp.u(101), pg_temp.u(452), pg_temp.u(473), pg_temp.u(484));
insert into public.item_variant_values (workspace_id, variant_id, dimension_id, value_id) select pg_temp.u(102), pg_temp.u(a), pg_temp.u(d), pg_temp.u(v)
  from (values (441, 471, 481), (442, 471, 482), (443, 471, 481), (445, 471, 481), (446, 471, 482)) x(a, d, v);
insert into public.supplier_item_mappings (workspace_id, supplier_id, item_id, variant_id, article_ref) values
  (pg_temp.u(102), pg_temp.u(401), pg_temp.u(431), pg_temp.u(441), 'P-RED'), (pg_temp.u(102), pg_temp.u(401), pg_temp.u(431), pg_temp.u(442), 'P-BLUE'),
  (pg_temp.u(102), pg_temp.u(401), pg_temp.u(433), null, 'CAP'), (pg_temp.u(102), pg_temp.u(401), pg_temp.u(435), pg_temp.u(446), 'SCARF-BLUE');
insert into public.item_codes (workspace_id, item_id, variant_id, code, kind) values (pg_temp.u(101), pg_temp.u(421), pg_temp.u(451), 'P-RED', 'own'),
  (pg_temp.u(101), pg_temp.u(421), pg_temp.u(452), 'P-BLUE', 'own'), (pg_temp.u(101), pg_temp.u(423), null, 'CAP', 'own');
do $do$ begin
  perform public.stock_apply_lines(pg_temp.u(101), pg_temp.u(201), gen_random_uuid(), (select jsonb_agg(jsonb_build_object('item_id', pg_temp.u(421), 'variant_id', v, 'quantity', '90',
     'to', (select l.id from public.stock_locations l where l.workspace_id = pg_temp.u(101) and l.code = 'MAIN'),
     'from', (select l.id from public.stock_locations l where l.workspace_id = pg_temp.u(101) and l.kind = 'supplier' order by l.created_datetime limit 1)))
    from unnest(array[pg_temp.u(451), pg_temp.u(452)]) v), 'receipt', now(), '{}'::jsonb, 'put_away');
end $do$;

-- the buyer saves the order k with these lines; a line is {item, variant or absent, quantity}
create or replace function pg_temp.saves(p_k text, p_lines jsonb) returns text language plpgsql as $f$
declare v text; o public.purchase_orders;
begin
  select p.* into o from public.purchase_orders p join t on t.id = p.id where t.k = p_k;
  v := pg_temp.as_user(2, format('select public.save_purchase_order_v1(%L, gen_random_uuid(), %s, %L)::text', pg_temp.u(102), coalesce(o.revision, 0),
    jsonb_strip_nulls(jsonb_build_object('order_id', o.id, 'supplier_id', pg_temp.u(401), 'currency', 'EUR')) || jsonb_build_object('lines',
      (select jsonb_agg(jsonb_build_object('service_id', pg_temp.u((e ->> 'item')::int), 'description', coalesce(e ->> 'text', 'Shirt'), 'quantity', coalesce(e ->> 'quantity', '2'),
         'unit', 'piece', 'unit_price_cents', 900) || case when e ? 'variant' then jsonb_build_object('variant_id', pg_temp.u((e ->> 'variant')::int)) else '{}' end order by i)
         from jsonb_array_elements(p_lines) with ordinality x(e, i)))));
  if v like 'ERR%' then return v; end if;
  insert into t values (p_k, (v::jsonb ->> 'id')::uuid) on conflict do nothing;
  return (select string_agg(coalesce(l ->> 'variant', 'none'), ', ' order by (l ->> 'line_no')::int) from jsonb_array_elements(v::jsonb -> 'lines') l);
end $f$;
-- the buyer sends the order and proposes it to the seller, the seller takes it: its draft's first line
create or replace function pg_temp.reaches(p_k text) returns jsonb language plpgsql as $f$
declare o public.purchase_orders; v jsonb; r public.interworkspace_orders;
begin
  select p.* into o from public.purchase_orders p join t on t.id = p.id where t.k = p_k;
  perform pg_temp.must(pg_temp.as_user(2, format('select public.mark_purchase_order_sent_v1(%L, %L, %s, gen_random_uuid())::text', pg_temp.u(102), o.id, o.revision)));
  select p.* into o from public.purchase_orders p where p.id = o.id;
  perform pg_temp.must(pg_temp.as_user(2, format('select public.propose_counterpart_v1(%L, ''purchase_order'', %L, %L, %s, gen_random_uuid())::text', pg_temp.u(102), o.id, pg_temp.u(101), o.revision)));
  select x.* into r from public.interworkspace_orders x where x.purchase_order_id = o.id;
  perform pg_temp.must(pg_temp.as_user(1, format('select public.accept_counterpart_v1(%L, %L, %s, gen_random_uuid())::text', pg_temp.u(101), r.id, r.version)));
  update t set id = r.id where k = p_k;
  return (select v.lines -> 0 from public.customer_order_revisions v where v.order_id = (pg_temp.row_of(p_k)).sales_order_id);
end $f$;
create or replace function pg_temp.on_hand(p_ws int, p_variant int) returns text language sql as $f$
  select trim_scale(coalesce(sum(b.quantity), 0))::text from public.stock_balances b
   where b.workspace_id = pg_temp.u(p_ws) and b.variant_id = pg_temp.u(p_variant) and public.stock_real_site(b.location_id) is not null
$f$;
-- the buyer receives one of the order k and puts it away, naming the variant or not
create or replace function pg_temp.receives(p_k text, p_more jsonb default '{}') returns text language sql as $f$
  select pg_temp.as_user(2, format('select public.record_receipt_and_put_away_v1(%L, %L, %s, %L, %L, '''', gen_random_uuid(), %L) #>> ''{allocations,0,variant_id}''', pg_temp.u(102), o.id, o.revision,
    pg_temp.today(), '[{"line_no": 1, "quantity": "1"}]', jsonb_build_array(jsonb_build_object('line_no', 1, 'quantity', '1', 'location_id',
      (select l.id from public.stock_locations l where l.workspace_id = pg_temp.u(102) and l.code = 'MAIN')) || p_more)))
    from public.purchase_orders o where o.id = (pg_temp.row_of(p_k)).purchase_order_id
$f$;

-- ── red ordered, red shipped, red on the shelf ──────────────────────────────────────────────────────────
select is(pg_temp.saves('red', '[{"item": 431, "variant": 441}]'), 'Colour: Red', 'the order names the variant');
create temp table first as select pg_temp.reaches('red') as line;
select is((select line ->> 'variant_id' from first), pg_temp.u(451)::text, 'the draft of the seller has its own red');
select is((select line ->> 'description' from first), 'Shirt', 'and says nothing twice');
select ok(not exists (select 1 from public.interworkspace_orders o where o.payload::text like '%' || pg_temp.u(441) || '%'), 'no id of the buyer goes to the seller');
select ok(pg_temp.confirm('red') not like 'ERR%', 'the seller confirms');
select is((select x.state from public.interworkspace_sync(pg_temp.row_of('red')) x), 'in_sync', 'and the two documents say the same');
select ok(pg_temp.as_user(1, format('select public.deliver_goods_v1(%L, ''order'', %L, %L, gen_random_uuid())::text', pg_temp.u(101), (pg_temp.row_of('red')).sales_order_id,
  (select jsonb_build_array(jsonb_build_object('line_id', line ->> 'line_id', 'quantity', '2')) from first))) not like 'ERR%', 'the seller delivers');
select is(pg_temp.on_hand(101, 451) || ' ' || pg_temp.on_hand(101, 452), '88 90', 'its red goes down, its blue does not');
select is(public.interworkspace_shipment(pg_temp.row_of('red')) #>> '{lines,0,variant}', 'Colour: Red', 'the shipment names the variant in the words of the buyer');
select ok(public.interworkspace_shipment(pg_temp.row_of('red'))::text not like '%' || pg_temp.u(451) || '%', 'and no id of the seller');
select is(pg_temp.receives('red'), pg_temp.u(441)::text, 'the receipt starts from the variant of the line');
select is(pg_temp.on_hand(102, 441) || ' ' || pg_temp.on_hand(102, 442), '1 0', 'red is on the shelf, blue is not');
select is(pg_temp.receives('red', jsonb_build_object('variant_id', pg_temp.u(442))), pg_temp.u(442)::text, 'a person may say that blue arrived');
select is((select l.variant_id from public.purchase_order_lines l where l.order_id = (pg_temp.row_of('red')).purchase_order_id), pg_temp.u(441), 'the order is not rewritten');

-- ── what no code names is asked ─────────────────────────────────────────────────────────────────────────
do $do$ begin perform pg_temp.saves('hat', '[{"item": 433, "variant": 443, "text": "Hat"}]'); perform pg_temp.saves('scarf', '[{"item": 435, "variant": 445, "text": "Scarf"}]'); end $do$;
select is((select concat_ws('|', e ->> 'item_id' = pg_temp.u(423)::text, e ->> 'variant_id', e ->> 'description') from pg_temp.reaches('hat') e), 't|Hat · Colour: Red',
  'a code of the item finds the item, and the variant is left to a person, with the words of the buyer');
select ok(pg_temp.confirm('hat') like 'ERR%', 'the seller cannot confirm before it chose');
select is((select concat_ws('|', e ->> 'item_id', e ->> 'variant_id', e ->> 'description') from pg_temp.reaches('scarf') e), 'Scarf · Colour: Red', 'the code of blue is never sent for red');

-- ── a change of the variant is a change of the order ────────────────────────────────────────────────────
select is(public.interworkspace_same_thing(pg_temp.row_of('red'), '{"description": "Shirt", "article_code": "P-RED"}', '{"description": "Shirt", "article_code": "P-RED"}'), true, 'the same variant is the same thing');
select is(public.interworkspace_same_thing(pg_temp.row_of('red'), '{"description": "Shirt", "article_code": "P-BLUE"}', '{"description": "Shirt", "article_code": "P-RED"}'), false, 'another one is not');
select throws_ok(format('update public.purchase_order_lines set variant_id = %L where order_id = %L', pg_temp.u(442), (pg_temp.row_of('red')).purchase_order_id), 'P0001', null, 'the variant of a sent line is frozen');

-- ── red changed to blue after it was sent ────────────────────────────────────────────────────────────────
-- the variant of the first line of the two documents of the order k: the buyer's, then the seller's in force and its open draft
create or replace function pg_temp.both(p_k text) returns text language sql as $f$
  select concat_ws(' ', (select v.canonical from public.purchase_order_lines l join public.item_variants v on v.id = l.variant_id where l.order_id = o.purchase_order_id order by l.line_no limit 1), '/',
    (select string_agg(r.status || ' ' || coalesce(v.canonical, 'none'), ', ' order by r.revision) from public.customer_order_revisions r left join public.item_variants v on v.id = (r.lines #>> '{0,variant_id}')::uuid
      where r.order_id = o.sales_order_id and r.superseded_at is null)) from (select (pg_temp.row_of(p_k)).*) o
$f$;
-- somebody accepts the change of the other side that waits
create or replace function pg_temp.accepts(n int, p_ws int, p_k text) returns text language sql as $f$
  select coalesce((select pg_temp.as_user(n, format('select public.accept_counterpart_change_v1(%L, %L, %s, gen_random_uuid())::text', pg_temp.u(p_ws), c.id, c.number))
    from public.interworkspace_changes c where c.order_id = (select id from t where k = p_k) and c.state = 'pending'), 'ERR nothing waits')
$f$;
-- the seller offers a red one: accepted, the buyer's order is made of it
do $do$ begin perform pg_temp.joined('offer', jsonb_build_array(pg_temp.line(21, 'Polo', '2', '9', 'piece', jsonb_build_object('supply', 'goods', 'item_id', pg_temp.u(421), 'variant_id', pg_temp.u(451))))); end $do$;
select is(pg_temp.both('offer'), 'red / confirmed red', 'a red one the seller offers is a red one in the order of the buyer');
-- the seller changes it to blue
do $do$
declare r public.customer_order_revisions;
begin
  perform pg_temp.must(pg_temp.as_user(1, format('select public.amend_customer_order_v1(%L, %L)::text', pg_temp.u(101), (pg_temp.row_of('offer')).sales_order_id)));
  select * into r from public.customer_order_revisions v where v.order_id = (pg_temp.row_of('offer')).sales_order_id and v.status = 'draft';
  perform pg_temp.must(pg_temp.as_user(1, format('select public.save_customer_order_draft_v1(%L, %L, %s, %L, %L, %L, '''', '''', %L)::text', pg_temp.u(101), r.order_id, r.draft_version, pg_temp.u(301), r.ordered_on, r.requested_on,
    jsonb_set(r.lines, '{0,variant_id}', to_jsonb(pg_temp.u(452))))));
  perform pg_temp.must(pg_temp.confirm('offer'));
end $do$;
select is(pg_temp.both('offer'), 'red / confirmed blue', 'the seller sends blue instead of red, and the order of the buyer waits');
select is((select c.payload #>> '{lines,0,variant}' from public.interworkspace_changes c where c.order_id = (select id from t where k = 'offer') and c.state = 'pending'), 'Colour: Blue', 'what it is asked about names the variant in words');
select ok(pg_temp.accepts(2, 102, 'offer') not like 'ERR%', 'the buyer accepts it');
select is(pg_temp.both('offer'), 'blue / confirmed blue', 'and its order says blue');
select is(pg_temp.receives('offer'), pg_temp.u(442)::text, 'blue is what the receipt puts on the shelf');
-- a colour the buyer has no variant for: its order says it in words and chooses none
insert into public.item_variants (id, workspace_id, item_id, canonical, active) values (pg_temp.u(454), pg_temp.u(101), pg_temp.u(421), 'green', true);
insert into public.item_dimension_values (id, workspace_id, dimension_id, label) values (pg_temp.u(485), pg_temp.u(101), pg_temp.u(473), 'Green');
insert into public.item_variant_values (workspace_id, variant_id, dimension_id, value_id) values (pg_temp.u(101), pg_temp.u(454), pg_temp.u(473), pg_temp.u(485));
do $do$ begin perform pg_temp.joined('green', jsonb_build_array(pg_temp.line(22, 'Polo', '2', '9', 'piece', jsonb_build_object('supply', 'goods', 'item_id', pg_temp.u(421), 'variant_id', pg_temp.u(454))))); end $do$;
select is((select concat_ws('|', l.description, l.variant_id) from public.purchase_order_lines l where l.order_id = (pg_temp.row_of('green')).purchase_order_id), 'Polo · Colour: Green', 'a variant the buyer does not know stands in the text of its line');
select is((select x.state from public.interworkspace_sync(pg_temp.row_of('green')) x), 'in_sync', 'and the two orders say the same');
-- the buyer changes its order: blue in the place of red
do $do$ begin perform pg_temp.saves('swap', '[{"item": 431, "variant": 441}]'); perform pg_temp.reaches('swap'); perform pg_temp.must(pg_temp.confirm('swap')); end $do$;
select ok(pg_temp.as_user(2, format('select public.change_counterpart_v1(%L, %L, %s, %L, null, gen_random_uuid())::text', pg_temp.u(102), (select id from t where k = 'swap'),
  (select o.revision from public.purchase_orders o where o.id = (pg_temp.row_of('swap')).purchase_order_id), '[{"description": "Shirt", "quantity": "2", "unit": "piece", "article_code": "P-BLUE"}]')) not like 'ERR%', 'the buyer asks for blue instead');
select ok(pg_temp.accepts(1, 101, 'swap') not like 'ERR%', 'the seller accepts it');
select is(pg_temp.both('swap'), 'red / confirmed red, draft blue', 'and its draft has its blue');

-- ── what is reordered, and what a customer's order asks for ───────────────────────────────────────────────
-- the variants of the lines of a purchase order as its save answers, in the order of its lines
create or replace function pg_temp.variants(p_order jsonb) returns text language sql as $f$
  select string_agg(coalesce(l ->> 'variant', 'none'), ', ' order by (l ->> 'line_no')::int) from jsonb_array_elements(p_order -> 'lines') l
$f$;
create or replace function pg_temp.draft(p_lines jsonb) returns text language sql as $f$
  select case when a like 'ERR%' then a else pg_temp.variants(a::jsonb) end from (select pg_temp.as_user(2, format('select public.create_replenishment_draft_v1(%L, gen_random_uuid(), %L, %L)::text', pg_temp.u(102), pg_temp.u(401), p_lines)) as a) x
$f$;
do $do$ begin
  update public.workspaces set feature_flags = feature_flags || '{"stockReorder": true, "supplierItems": true}' where id = pg_temp.u(102);
  insert into public.members (id, workspace_id, status) values (pg_temp.u(302), pg_temp.u(102), 'customer');
end $do$;
-- the preferred article of a scarf is that of its red
do $do$ begin
  insert into public.supplier_item_mappings (id, workspace_id, supplier_id, item_id, variant_id, article_ref, preferred) values (pg_temp.u(499), pg_temp.u(102), pg_temp.u(401), pg_temp.u(435), pg_temp.u(445), 'SCARF-RED', true);
  update public.supplier_item_mappings set preferred = true where workspace_id = pg_temp.u(102) and article_ref in ('P-RED', 'P-BLUE', 'CAP');
end $do$;
select is(pg_temp.draft(jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(431), 'variant_id', pg_temp.u(442), 'quantity', '3'), jsonb_build_object('item_id', pg_temp.u(435), 'quantity', '1', 'mapping_id', pg_temp.u(499)),
  jsonb_build_object('item_id', pg_temp.u(433), 'quantity', '1'))), 'Colour: Blue, Colour: Red, none', 'the reorder draft has the variant that runs short, or that of the article that was chosen, and none where neither names one');
-- a customer of the buyer orders a blue shirt: what the page of supply reads of its line is what it asks the draft for
create temp table wanted as select pg_temp.must(pg_temp.as_user(2, format('select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, '''', '''', %L)::text', pg_temp.u(102), pg_temp.u(302),
  jsonb_build_array(pg_temp.line(31, 'Shirt', '2', '30', 'piece', jsonb_build_object('supply', 'goods', 'item_id', pg_temp.u(431), 'variant_id', pg_temp.u(442))))))) -> 'order_id' as id;
create temp table supply as select pg_temp.must(pg_temp.as_user(2, format('select public.order_supply_v1(%L, %L)::text', pg_temp.u(102), (select id #>> '{}' from wanted)))) #> '{lines,0}' as line;
select is((select line ->> 'variant_id' from supply), pg_temp.u(442)::text, 'the supply of a customer order names the variant of its line');
select is((select pg_temp.draft(jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(431), 'variant_id', line -> 'variant_id', 'quantity', '2', 'mapping_id', line #> '{offers,0,mapping_id}'))) from supply), 'Colour: Blue',
  'and the purchase order made for it has it');

-- ── another variant without a code ───────────────────────────────────────────────────────────────────────
-- the draft of the seller's order k, opened when none is, with these fields on its first line, and confirmed
create or replace function pg_temp.sets(p_k text, p_fields jsonb) returns text language plpgsql as $f$
declare s uuid := (pg_temp.row_of(p_k)).sales_order_id; r public.customer_order_revisions;
begin
  if not exists (select 1 from public.customer_order_revisions v where v.order_id = s and v.status = 'draft') then
    perform pg_temp.must(pg_temp.as_user(1, format('select public.amend_customer_order_v1(%L, %L)::text', pg_temp.u(101), s)));
  end if;
  select * into r from public.customer_order_revisions v where v.order_id = s and v.status = 'draft';
  perform pg_temp.must(pg_temp.as_user(1, format('select public.save_customer_order_draft_v1(%L, %L, %s, %L, %L, %L, '''', '''', %L)::text', pg_temp.u(101), s, r.draft_version, pg_temp.u(301), r.ordered_on, r.requested_on,
    jsonb_set(r.lines, '{0}', (r.lines -> 0) || p_fields))));
  return pg_temp.confirm(p_k);
end $f$;
-- how the two orders of k stand
create or replace function pg_temp.stands(p_k text) returns text language sql as $f$ select x.state from public.interworkspace_sync(pg_temp.row_of(p_k)) x $f$;
-- the first line of the buyer's order k: its item, its variant and its text
create or replace function pg_temp.bought(p_k text) returns text language sql as $f$
  select concat_ws('|', s.name, coalesce(v.canonical, 'open'), l.description, trim_scale(l.quantity)) from public.purchase_order_lines l left join public.services s on s.id = l.service_id
    left join public.item_variants v on v.id = l.variant_id where l.order_id = (pg_temp.row_of(p_k)).purchase_order_id order by l.line_no limit 1
$f$;
-- the buyer asks for these lines instead
create or replace function pg_temp.wishes(p_k text, p_lines jsonb) returns text language sql as $f$
  select pg_temp.as_user(2, format('select public.change_counterpart_v1(%L, %L, %s, %L, null, gen_random_uuid())::text', pg_temp.u(102), (select id from t where k = p_k), o.revision, p_lines))
    from public.purchase_orders o where o.id = (pg_temp.row_of(p_k)).purchase_order_id
$f$;
do $do$ begin perform pg_temp.saves('uncoded', '[{"item": 431, "variant": 441}]'); perform pg_temp.reaches('uncoded'); perform pg_temp.must(pg_temp.confirm('uncoded'));
  perform pg_temp.must(pg_temp.sets('uncoded', jsonb_build_object('variant_id', pg_temp.u(454)))); end $do$;
select is(pg_temp.stands('uncoded') || ' ' || pg_temp.bought('uncoded'), 'pending_buyer Shirt|red|Shirt|2', 'the seller picks a variant without a code: the buyer is asked');
do $do$ begin perform pg_temp.must(pg_temp.accepts(2, 102, 'uncoded')); end $do$;
select is(pg_temp.stands('uncoded') || ' ' || pg_temp.bought('uncoded'), 'in_sync Shirt|open|Shirt · Colour: Green|2', 'after the yes its line keeps the item, says what the seller wrote and leaves the variant open');
select is(pg_temp.receives('uncoded'), 'ERR DKG11 {"field": "allocations[0].variant_id", "reason": "variant_required"}', 'so the receipt asks which one it is');

-- the buyer's green has a code the seller does not know
insert into public.item_variants (id, workspace_id, item_id, canonical, active) values (pg_temp.u(444), pg_temp.u(102), pg_temp.u(431), 'green', true);
insert into public.item_dimension_values (id, workspace_id, dimension_id, label) values (pg_temp.u(486), pg_temp.u(102), pg_temp.u(471), 'Green');
insert into public.item_variant_values (workspace_id, variant_id, dimension_id, value_id) values (pg_temp.u(102), pg_temp.u(444), pg_temp.u(471), pg_temp.u(486));
insert into public.supplier_item_mappings (workspace_id, supplier_id, item_id, variant_id, article_ref) values (pg_temp.u(102), pg_temp.u(401), pg_temp.u(431), pg_temp.u(444), 'P-GREEN');
do $do$ begin perform pg_temp.saves('wish', '[{"item": 431, "variant": 441}]'); perform pg_temp.reaches('wish'); perform pg_temp.must(pg_temp.confirm('wish'));
  perform pg_temp.must(pg_temp.wishes('wish', '[{"description": "Shirt", "quantity": "2", "unit": "piece", "article_code": "P-GREEN"}]')); perform pg_temp.must(pg_temp.accepts(1, 101, 'wish')); end $do$;
select is((select concat_ws('|', r.lines #>> '{0,description}', r.lines #>> '{0,item_id}' = pg_temp.u(421)::text, r.lines #>> '{0,variant_id}') from public.customer_order_revisions r
  where r.order_id = (pg_temp.row_of('wish')).sales_order_id and r.status = 'draft'), 'Shirt · Colour: Green|t', 'a colour the seller has no code for: its draft names it in words and has no variant');
select ok(pg_temp.sets('wish', '{"unit_price": "9"}') like 'ERR%', 'and is not confirmed before the seller chose');
select ok(pg_temp.sets('wish', jsonb_build_object('variant_id', pg_temp.u(454))) not like 'ERR%', 'it chooses its green');
do $do$ begin perform pg_temp.must(pg_temp.accepts(2, 102, 'wish')); end $do$;
select is(pg_temp.stands('wish') || ' ' || pg_temp.bought('wish'), 'in_sync Shirt|green|Shirt · Colour: Green|2', 'the buyer agrees to its price, and its order has its own green');

-- one colour in two languages: the buyer's hat is Red, the seller's is Rot
insert into public.item_dimensions (id, workspace_id, name) values (pg_temp.u(474), pg_temp.u(101), 'Farbe');
do $do$ begin perform public.stock_apply_lines(pg_temp.u(101), pg_temp.u(201), gen_random_uuid(), jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(423), 'variant_id', pg_temp.u(453), 'quantity', '9',
  'to', (select l.id from public.stock_locations l where l.workspace_id = pg_temp.u(101) and l.code = 'MAIN'),
  'from', (select l.id from public.stock_locations l where l.workspace_id = pg_temp.u(101) and l.kind = 'supplier' order by l.created_datetime limit 1))), 'receipt', now(), '{}'::jsonb, 'put_away'); end $do$;
insert into public.item_dimension_values (id, workspace_id, dimension_id, label) values (pg_temp.u(487), pg_temp.u(101), pg_temp.u(474), 'Rot');
insert into public.item_variant_values (workspace_id, variant_id, dimension_id, value_id) values (pg_temp.u(101), pg_temp.u(453), pg_temp.u(474), pg_temp.u(487));
do $do$ begin perform pg_temp.must(pg_temp.sets('hat', jsonb_build_object('variant_id', pg_temp.u(453)))); end $do$;
select is(pg_temp.stands('hat') || ' ' || pg_temp.bought('hat'), 'pending_buyer Hat|red|Hat|2', 'the same colour under another name is asked once');
do $do$ begin perform pg_temp.must(pg_temp.accepts(2, 102, 'hat')); end $do$;
select is(pg_temp.stands('hat') || ' ' || pg_temp.bought('hat'), 'in_sync Hat|open|Hat · Colour: Red · Farbe: Rot|2', 'the buyer agrees');
do $do$ begin perform pg_temp.must(pg_temp.wishes('hat', jsonb_build_array(jsonb_build_object('quantity', '3', 'id', (select l.id from public.purchase_order_lines l where l.order_id = (pg_temp.row_of('hat')).purchase_order_id)))));
  perform pg_temp.must(pg_temp.accepts(1, 101, 'hat')); perform pg_temp.must(pg_temp.confirm('hat')); end $do$;
select is(pg_temp.stands('hat') || ' ' || pg_temp.bought('hat'), 'in_sync Hat|open|Hat · Colour: Red · Farbe: Rot|3', 'another quantity brings no question about the colour');

-- the buyer left it open; and an order without variants
do $do$ begin perform pg_temp.saves('open', '[{"item": 433, "text": "Hat"}]'); perform pg_temp.reaches('open'); perform pg_temp.must(pg_temp.sets('open', jsonb_build_object('variant_id', pg_temp.u(453)))); end $do$;
select is(pg_temp.stands('open') || ' ' || pg_temp.bought('open'), 'in_sync Hat|open|Hat|2', 'where the buyer left the variant open the choice of the seller is no change');
select ok(pg_temp.as_user(1, format('select public.deliver_goods_v1(%L, ''order'', %L, %L, gen_random_uuid())::text', pg_temp.u(101), (pg_temp.row_of('open')).sales_order_id,
  (select jsonb_build_array(jsonb_build_object('line_id', r.lines #>> '{0,line_id}', 'quantity', '1')) from public.customer_order_revisions r where r.order_id = (pg_temp.row_of('open')).sales_order_id and r.status = 'confirmed'))) not like 'ERR%', 'the seller delivers its red cap');
select is(public.interworkspace_shipment(pg_temp.row_of('open')) #>> '{lines,0,variant}', 'Farbe: Rot', 'and the order of the buyer says which one comes');
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values (pg_temp.u(437), pg_temp.u(102), 'Mug', 900, true, 'piece', 'none', true);
do $do$ begin perform pg_temp.saves('mug', '[{"item": 437, "text": "Mug"}]'); perform pg_temp.reaches('mug'); perform pg_temp.must(pg_temp.confirm('mug')); end $do$;
select is(pg_temp.stands('mug') || ' ' || pg_temp.bought('mug'), 'in_sync Mug|open|Mug|2', 'and without a variant on either side nothing is asked');
do $do$ begin perform pg_temp.must(pg_temp.sets('mug', '{"quantity": "3"}')); perform pg_temp.must(pg_temp.accepts(2, 102, 'mug')); end $do$;
select is(pg_temp.stands('mug') || ' ' || pg_temp.bought('mug'), 'in_sync Mug|open|Mug|3', 'a change of its quantity is one');

-- ── refusals, and an app of before ──────────────────────────────────────────────────────────────────────
select is(pg_temp.saves('wrong', '[{"item": 431}, {"item": 431, "variant": 443}]'), 'ERR DKG11 {"field": "lines[1].variant_id", "reason": "variant_unknown"}', 'a variant of another item is refused, with its line');
select is(pg_temp.saves('old', '[{"item": 431, "variant": 441}, {"item": 431, "variant": 442}, {"item": 431}]'), 'Colour: Red, Colour: Blue, none', 'a line may leave the variant open');
select is(pg_temp.saves('old', '[{"item": 431, "quantity": "7"}, {"item": 431, "quantity": "8"}, {"item": 431, "quantity": "9"}]'), 'Colour: Red, Colour: Blue, none', 'an app that does not know the variant changes quantities and erases none');
select is(pg_temp.saves('old', '[{"item": 431, "quantity": "8"}, {"item": 431, "quantity": "9"}]'), 'Colour: Blue, none', 'takes a line out and the others keep theirs');
select is(pg_temp.saves('old', '[{"item": 431, "quantity": "9"}, {"item": 431, "quantity": "5"}]'), 'none, none', 'and where nothing tells the lines apart no variant is guessed');
select is(pg_temp.saves('old', '[{"item": 431, "variant": 441}]') || '; ' || pg_temp.saves('old', '[{"item": 431, "text": "Shirts", "quantity": "3"}, {"item": 433}]'), 'Colour: Red; Colour: Red, none', 'its new line has none');

-- ── what goes to a business on another server ───────────────────────────────────────────────────────────
select is((select public.remote_order_terms(o) #>> '{lines,0,description}' from public.purchase_orders o where o.id = (pg_temp.row_of('red')).purchase_order_id), 'Shirt · Colour: Red',
  'an order to another server names the variant in the text of its line');

-- ── the name in the list of the orders ───────────────────────────────────────────────────────────────────
select is(pg_temp.as_user(2, format('select string_agg(public.purchase_line_variant(l), '', '') from public.purchase_order_lines l where l.order_id = %L', (pg_temp.row_of('red')).purchase_order_id)),
  'Colour: Red', 'whoever may read the order reads what its variant is called');
select is(pg_temp.as_user(1, format('select string_agg(public.purchase_line_variant(l), '', '') from public.purchase_order_lines l where l.order_id = %L', (pg_temp.row_of('red')).purchase_order_id)),
  null, 'and the other business does not, by any way');
select is((select pg_temp.as_user(2, format('select coalesce(public.purchase_line_variant(%L::public.purchase_order_lines), ''no name'')', l::text), true)
    from public.purchase_order_lines l where l.order_id = (pg_temp.row_of('red')).purchase_order_id), 'no name', 'an assistant gets no name, also for a line of its own business');
select * from finish();
rollback;
