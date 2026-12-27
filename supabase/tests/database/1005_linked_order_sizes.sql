-- SPDX-License-Identifier: AGPL-3.0-or-later
-- An order to a linked supplier names its code of a line only when exactly one fits: with a code for each size none is sent, and
-- the line says so to the buyer before the order goes. At the seller an item with variants and none chosen waits for the choice:
-- the draft names the line, nothing is reserved and nothing is confirmed. Rolled back.
begin;
select plan(27);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8050-%s', lpad((n + 509400000)::text, 12, '0'))::uuid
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
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'sizes-' || n || '@deskilo.test', '',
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
-- the buyer's things: a shirt with a code for each colour, a cup with one code, a hat with one of the item and one of a colour, two
-- codes of a belt, a scarf with one colour's code only, and a glove without any
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(431), pg_temp.u(102), 'Shirt', 3000, true, 'piece', 'none', true), (pg_temp.u(432), pg_temp.u(102), 'Cup', 500, true, 'piece', 'none', true),
  (pg_temp.u(433), pg_temp.u(102), 'Hat', 900, true, 'piece', 'none', true), (pg_temp.u(434), pg_temp.u(102), 'Belt', 900, true, 'piece', 'none', true),
  (pg_temp.u(435), pg_temp.u(102), 'Scarf', 900, true, 'piece', 'none', true), (pg_temp.u(436), pg_temp.u(102), 'Glove', 900, true, 'piece', 'none', true),
  (pg_temp.u(421), pg_temp.u(101), 'Hat of the seller', 900, true, 'piece', 'none', true);
insert into public.item_variants (id, workspace_id, item_id, canonical, active) values
  (pg_temp.u(441), pg_temp.u(102), pg_temp.u(431), 'red', true), (pg_temp.u(442), pg_temp.u(102), pg_temp.u(431), 'blue', true),
  (pg_temp.u(443), pg_temp.u(102), pg_temp.u(433), 'red', true), (pg_temp.u(445), pg_temp.u(102), pg_temp.u(435), 'red', true),
  (pg_temp.u(451), pg_temp.u(101), pg_temp.u(421), 'red', true), (pg_temp.u(452), pg_temp.u(101), pg_temp.u(421), 'blue', true);
insert into public.supplier_item_mappings (id, workspace_id, supplier_id, item_id, variant_id, article_ref) values
  (pg_temp.u(461), pg_temp.u(102), pg_temp.u(401), pg_temp.u(431), pg_temp.u(441), 'SHIRT-RED'), (pg_temp.u(462), pg_temp.u(102), pg_temp.u(401), pg_temp.u(431), pg_temp.u(442), 'SHIRT-BLUE'),
  (pg_temp.u(463), pg_temp.u(102), pg_temp.u(401), pg_temp.u(432), null, 'CUP'), (pg_temp.u(464), pg_temp.u(102), pg_temp.u(401), pg_temp.u(433), null, 'HAT'),
  (pg_temp.u(465), pg_temp.u(102), pg_temp.u(401), pg_temp.u(433), pg_temp.u(443), 'A-HAT-RED'), (pg_temp.u(466), pg_temp.u(102), pg_temp.u(401), pg_temp.u(434), null, 'BELT-1'),
  (pg_temp.u(467), pg_temp.u(102), pg_temp.u(401), pg_temp.u(434), null, 'BELT-2'), (pg_temp.u(468), pg_temp.u(102), pg_temp.u(401), pg_temp.u(435), pg_temp.u(445), 'SCARF-RED');
insert into public.item_codes (workspace_id, item_id, code, kind) values (pg_temp.u(101), pg_temp.u(421), 'HAT', 'own');

-- the buyer's order of one of each of these things, called k; sent when p_sent
create or replace function pg_temp.orders(p_k text, p_items int[], p_sent boolean default true) returns void language plpgsql as $f$
declare v uuid;
begin
  v := (pg_temp.must(pg_temp.as_user(2, format('select public.save_purchase_order_v1(%L, gen_random_uuid(), 0, %L)::text', pg_temp.u(102), jsonb_build_object('supplier_id', pg_temp.u(401), 'currency', 'EUR',
    'lines', (select jsonb_agg(jsonb_build_object('service_id', pg_temp.u(n), 'description', s.name || ', red', 'quantity', '2', 'unit', 'piece', 'unit_price_cents', 900) order by i)
                from unnest(p_items) with ordinality x(n, i) join public.services s on s.id = pg_temp.u(n)))))) ->> 'id')::uuid;
  if p_sent then perform pg_temp.must(pg_temp.as_user(2, format('select public.mark_purchase_order_sent_v1(%L, %L, 1, gen_random_uuid())::text', pg_temp.u(102), v))); end if;
  insert into t values (p_k, v);
end $f$;
-- the lines of a list as: code, or several, or none
create or replace function pg_temp.codes(p_lines jsonb) returns text language sql as $f$
  select string_agg(coalesce(e ->> 'article_code', case when (e ->> 'several_codes')::boolean then 'several' else 'none' end), ', ' order by i)
    from jsonb_array_elements(p_lines) with ordinality x(e, i)
$f$;
-- what the order k tells the supplier of its lines, and the mark the buyer reads at each of them
create or replace function pg_temp.told(p_k text) returns text language sql as $f$
  select pg_temp.codes(public.interworkspace_purchase_terms(o) -> 'lines') from public.purchase_orders o where o.id = (select id from t where k = p_k)
$f$;
create or replace function pg_temp.marks(p_k text) returns text language sql as $f$
  select string_agg(coalesce(e ->> 'several_codes', 'absent'), ', ' order by i) from jsonb_array_elements(public.purchase_order_json((select id from t where k = p_k)) -> 'lines') with ordinality x(e, i)
$f$;
create or replace function pg_temp.proposes(p_k text) returns text language sql as $f$
  select pg_temp.as_user(2, format('select public.propose_counterpart_v1(%L, ''purchase_order'', %L, %L, %s, gen_random_uuid())::text', pg_temp.u(102), o.id, pg_temp.u(101), o.revision))
    from public.purchase_orders o where o.id = (select id from t where k = p_k)
$f$;

-- ── the buyer ───────────────────────────────────────────────────────────────────────────────────────────
do $do$ begin perform pg_temp.orders('draft', array[431, 432], false); perform pg_temp.orders('shirt', array[431]); perform pg_temp.orders('all', array[432, 433, 434, 435, 436]); end $do$;
select is(pg_temp.told('shirt'), 'several', 'two codes for two sizes: none is sent and the line is marked');
select is(pg_temp.marks('draft'), 'true, false', 'the buyer reads it at the line of the draft, before sending');
select is(pg_temp.marks('shirt'), 'true', 'and of the order that is not sent to the supplier yet');
select is(pg_temp.told('all'), 'CUP, HAT, several, SCARF-RED, none', 'one code fits: the only one, or the one of the item; two of the item do not, and no code is none');
update public.supplier_item_mappings set preferred = true where id = pg_temp.u(461);
select is(pg_temp.told('shirt'), 'several', 'a preferred code of one size is still the code of one size');
update public.supplier_item_mappings set preferred = true where id = pg_temp.u(467);
select is(pg_temp.told('all'), 'CUP, HAT, BELT-2, SCARF-RED, none', 'of two codes of the item the preferred one is sent');
update public.supplier_item_mappings set active = false where id = pg_temp.u(462);
select is(pg_temp.told('shirt') || ' ' || pg_temp.marks('shirt'), 'SHIRT-RED false', 'a code that is no longer used does not count');
update public.supplier_item_mappings set active = true where id = pg_temp.u(462);
select is(pg_temp.told('shirt') || ' ' || pg_temp.marks('shirt'), 'several true', 'and counts again when it is');
update public.party_links set state = 'revoked' where id = pg_temp.u(502);
select is(pg_temp.marks('shirt'), 'false', 'a supplier that is not linked is told no codes: the line has no mark');
update public.party_links set state = 'confirmed' where id = pg_temp.u(502);
update public.workspaces set feature_flags = feature_flags || '{"interWorkspaceOrders": false}' where id = pg_temp.u(102);
select is(pg_temp.marks('shirt'), 'false', 'nor without orders between businesses');
update public.workspaces set feature_flags = feature_flags || '{"interWorkspaceOrders": true}' where id = pg_temp.u(102);
select ok(pg_temp.proposes('shirt') not like 'ERR%', 'the order goes to the supplier all the same');
select is((select pg_temp.codes(o.payload -> 'lines') from public.interworkspace_orders o where o.purchase_order_id = (select id from t where k = 'shirt')), 'several', 'and names no code there');
select is((select o.payload #>> '{lines,0,description}' from public.interworkspace_orders o where o.purchase_order_id = (select id from t where k = 'shirt')), 'Shirt, red', 'but the words of the buyer');

-- ── the seller ──────────────────────────────────────────────────────────────────────────────────────────
create or replace function pg_temp.accepts(p_k text) returns text language sql as $f$
  select pg_temp.as_user(1, format('select public.accept_counterpart_v1(%L, %L, %s, gen_random_uuid())::text', pg_temp.u(101), o.id, o.version))
    from public.interworkspace_orders o where o.purchase_order_id = (select id from t where k = p_k)
$f$;
create or replace function pg_temp.draft(p_k text) returns public.customer_order_revisions language sql as $f$
  select r from public.customer_order_revisions r join public.interworkspace_orders o on o.sales_order_id = r.order_id
   where o.purchase_order_id = (select id from t where k = p_k) order by r.revision desc limit 1
$f$;
create or replace function pg_temp.confirms(p_k text) returns text language sql as $f$
  select pg_temp.as_user(1, format('select public.confirm_customer_order_v1(%L, %L, %s, %s) ->> ''replayed''', pg_temp.u(101), d.order_id, d.revision, d.draft_version)) from (select (pg_temp.draft(p_k)).*) d
$f$;
create or replace function pg_temp.reserved() returns text language sql as $f$
  select count(*)::text from public.customer_orders o join public.customer_order_revisions r on r.order_id = o.id and r.status = 'confirmed'
   where o.workspace_id = pg_temp.u(101) and r.lines::text like '%' || pg_temp.u(421) || '%'
$f$;
do $do$ begin perform pg_temp.must(pg_temp.accepts('shirt')); perform pg_temp.orders('hat', array[433]); perform pg_temp.must(pg_temp.proposes('hat')); perform pg_temp.must(pg_temp.accepts('hat')); end $do$;
select is((select e ? 'item_id' or e ? 'variant_id' from jsonb_array_elements((pg_temp.draft('shirt')).lines) e), false, 'a line without a code names no item and no variant at the seller');
select is((select e ->> 'description' from jsonb_array_elements((pg_temp.draft('shirt')).lines) e), 'Shirt, red', 'it says the words of the buyer');
select is(pg_temp.marks('shirt'), 'false', 'an order both businesses have asks for no words any more');
select is((select (e ->> 'item_id' = pg_temp.u(421)::text) || ' ' || coalesce(e ->> 'variant_id', 'open') from jsonb_array_elements((pg_temp.draft('hat')).lines) e), 'true open', 'the code of the item leaves the variant open in the draft');
select is(public.document_lines_missing(pg_temp.u(101), (pg_temp.draft('hat')).lines), array['line_1_variant'], 'and the draft names the line that waits for the choice');
select is(pg_temp.confirms('hat'), 'ERR DKQ06 line_1_variant', 'the order is not confirmed before somebody chooses');
select is(pg_temp.reserved(), '0', 'and no goods are reserved');
select is((select pg_temp.as_user(1, format('select public.save_customer_order_draft_v1(%L, %L, %s, %L, %L, %L, '''', '''', %L)::text', pg_temp.u(101), d.order_id, d.draft_version, pg_temp.u(301), d.ordered_on, d.requested_on,
    (select jsonb_agg(e || jsonb_build_object('variant_id', pg_temp.u(451))) from jsonb_array_elements(d.lines) e))) like 'ERR%' from (select (pg_temp.draft('hat')).*) d), false, 'the seller chooses the variant');
select is(public.document_lines_missing(pg_temp.u(101), (pg_temp.draft('hat')).lines), '{}'::text[], 'the line waits for nothing any more');
select is(pg_temp.confirms('hat'), 'false', 'and the order is confirmed');
select is(pg_temp.reserved(), '1', 'its goods are reserved now');

-- ── the door ────────────────────────────────────────────────────────────────────────────────────────────
select is((select sync_state from public.interworkspace_orders where purchase_order_id = (select id from t where k = 'hat')), 'in_sync', 'the chosen variant is no difference between the two orders');
select is(has_function_privilege('authenticated', 'public.interworkspace_purchase_code(uuid, uuid, uuid)', 'execute') or has_function_privilege('anon', 'public.interworkspace_purchase_code(uuid, uuid, uuid)', 'execute'), false, 'the codes are read by no session of their own');
select is(has_function_privilege('authenticated', 'public.purchase_line_says_no_code(public.purchase_orders, uuid)', 'execute'), false, 'nor is the mark');

select * from finish();
rollback;
