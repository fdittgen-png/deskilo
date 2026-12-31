-- SPDX-License-Identifier: AGPL-3.0-or-later
-- 1564: an order whose price has the VAT in it goes to a linked business of the same server. The seller's order has the price as it was typed
-- where its VAT rate is the one of the buyer's line, else the price before VAT; both stay equal through every change, delivery and bill.
begin;
select plan(33);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8001-%s', lpad((n + 581430000)::text, 12, '0'))::uuid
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
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'vat-partner-' || n || '@deskilo.test', '',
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
-- the seller's order: its status and each revision that is open or in force with its lines
create or replace function pg_temp.sold(p_k text) returns text language sql as $f$
  select o.status || ': ' || string_agg(r.status || ' ' || (select string_agg(concat_ws(' ', e ->> 'description', e ->> 'quantity', coalesce(e ->> 'unit_price', '-')), ', ' order by i)
      from jsonb_array_elements(r.lines) with ordinality x(e, i)), ' / ' order by r.revision)
    from public.customer_orders o join public.customer_order_revisions r on r.order_id = o.id and r.superseded_at is null where o.id = (pg_temp.row_of(p_k)).sales_order_id group by o.id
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
-- a line of the purchase order with a quantity, for a wish
create or replace function pg_temp.want(p_k text, p_no int, p_qty text) returns jsonb language sql as $f$
  select jsonb_build_object('id', l.id, 'quantity', p_qty) from public.purchase_order_lines l where l.order_id = (pg_temp.row_of(p_k)).purchase_order_id and l.line_no = p_no
$f$;
create or replace function pg_temp.wish(p_k text, p_lines jsonb, p_day int default null, n int default 2, p_ws int default 102, p_request uuid default gen_random_uuid(), p_client boolean default false)
returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.change_counterpart_v1(%L, %L, %s, %L, %L, %L)::text', pg_temp.u(p_ws), (select id from t where k = p_k),
    (select o.revision from public.purchase_orders o where o.id = (pg_temp.row_of(p_k)).purchase_order_id), p_lines, pg_temp.today() + p_day, p_request), p_client)
$f$;
create or replace function pg_temp.settles(n int, p_ws int, p_k text, p_take boolean, p_request uuid default gen_random_uuid()) returns text language sql as $f$
  select pg_temp.as_user(n, case when p_take then format('select public.take_counterpart_v1(%L, %L, %L, %L)::text', pg_temp.u(p_ws), (select id from t where k = p_k), pg_temp.reads(n, p_ws, p_k) #>> '{theirs,digest}', p_request)
    else format('select public.send_counterpart_v1(%L, %L, %L)::text', pg_temp.u(p_ws), (select id from t where k = p_k), p_request) end)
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
-- a line of the buyer's order whose price has the VAT in it, unless p_more says otherwise
create or replace function pg_temp.buys(p_text text, p_qty text, p_cents int, p_percent text default '20', p_more jsonb default '{"price_gross": true}') returns jsonb language sql as $f$
  select jsonb_build_object('description', p_text, 'quantity', p_qty, 'unit', 'piece', 'unit_price_cents', p_cents, 'vat_rate_percent', p_percent) || p_more
$f$;
-- the buyer sends an order of these lines, the seller takes it in and, unless told otherwise, confirms it
create or replace function pg_temp.ordered(p_k text, p_lines jsonb, p_confirm boolean default true) returns void language plpgsql as $f$
declare v uuid;
begin
  v := (pg_temp.must(pg_temp.as_user(2, format('select public.save_purchase_order_v1(%L, gen_random_uuid(), 0, %L)::text', pg_temp.u(102),
    jsonb_build_object('supplier_id', pg_temp.u(401), 'currency', 'EUR', 'lines', p_lines)))) ->> 'id')::uuid;
  perform pg_temp.must(pg_temp.as_user(2, format('select public.mark_purchase_order_sent_v1(%L, %L, 1, gen_random_uuid())::text', pg_temp.u(102), v)));
  insert into t select p_k, (pg_temp.must(pg_temp.as_user(2, format('select public.propose_counterpart_v1(%L, ''purchase_order'', %L, %L, 2, gen_random_uuid())::text', pg_temp.u(102), v, pg_temp.u(101)))) ->> 'id')::uuid;
  perform pg_temp.must(pg_temp.as_user(1, format('select public.accept_counterpart_v1(%L, %L, 1, gen_random_uuid())::text', pg_temp.u(101), (select id from t where k = p_k))));
  if p_confirm then perform pg_temp.must(pg_temp.confirm(p_k)); end if;
end $f$;
-- the seller's order in force: each line with its price and what it is, and the amounts before VAT and with it
create or replace function pg_temp.sale(p_k text) returns text language sql as $f$
  select string_agg(concat_ws(' ', e ->> 'quantity', e ->> 'unit_price', e ->> 'basis'), ', ' order by i) || ': '
      || (select sum((f #>> '{commercial,amounts,net_minor}')::bigint) || ' ' || sum((f #>> '{commercial,amounts,gross_minor}')::bigint) from jsonb_array_elements(r.frozen -> 'lines') f)
    from public.customer_order_revisions r, jsonb_array_elements(r.lines) with ordinality x(e, i)
   where r.order_id = (pg_temp.row_of(p_k)).sales_order_id and r.status = 'confirmed' and r.superseded_at is null group by r.id
$f$;
-- the buyer's lines: the quantity, the price as it stands and whether the VAT is in it, and the amounts of the order before VAT and with it
create or replace function pg_temp.purchase(p_k text) returns text language sql as $f$
  select string_agg(concat_ws(' ', trim_scale(l.quantity), l.unit_price_cents, case when l.price_gross then 'gross' else 'net' end), ', ' order by l.line_no) || ': '
      || sum((public.purchase_order_line_amounts(l, l.quantity)).net) || ' ' || sum((public.purchase_order_line_amounts(l, l.quantity)).gross)
    from public.purchase_order_lines l where l.order_id = (pg_temp.row_of(p_k)).purchase_order_id
$f$;
-- whether a bill of the seller's own amounts for a line, times p_part, agrees with what the buyer took in
create or replace function pg_temp.bill(p_k text) returns text language plpgsql as $f$
declare v uuid; v_said record;
begin
  insert into public.purchase_documents (workspace_id, kind, state, supplier_id, original_reference, currency, submitter_member_id, payer_kind, purchase_order_id)
  values (pg_temp.u(102), 'bill', 'draft', pg_temp.u(401), gen_random_uuid()::text, 'EUR', pg_temp.u(202), 'unpaid', (pg_temp.row_of(p_k)).purchase_order_id) returning id into v;
  insert into public.purchase_lines (workspace_id, purchase_id, line_no, description, gross_cents, net_cents, tax_cents, tax_rate_percent)
  select pg_temp.u(102), v, i, 'Goods', g, n, g - n, 20 from public.customer_order_revisions r, jsonb_array_elements(r.frozen -> 'lines') with ordinality x(e, i)
   cross join lateral (select (e #>> '{commercial,amounts,gross_minor}')::int g, (e #>> '{commercial,amounts,net_minor}')::int n) a
   where r.order_id = (pg_temp.row_of(p_k)).sales_order_id and r.status = 'confirmed' and r.superseded_at is null;
  select * into v_said from public.purchase_variance(v);
  delete from public.purchase_lines where purchase_id = v;
  delete from public.purchase_documents where id = v;
  return v_said.agrees::text || ' ' || v_said.expected_cents;
end $f$;
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from) values
  (pg_temp.u(313), pg_temp.u(102), 'Normal 20 %', 20, 'S', false, true, '2000-01-01'), (pg_temp.u(314), pg_temp.u(101), 'Reduced 10 %', 10, 'S', false, true, '2000-01-01') on conflict do nothing;
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(102), 'purchase.variance_tolerance_percent', '0');

-- ── the whole way of two at 170.00 with 20 % in it ──
do $do$ begin perform pg_temp.ordered('a', jsonb_build_array(pg_temp.buys('Chair', '2', 17000))); end $do$;
select is((select (o).payload #>> '{lines,0,unit_price_cents}' || ' ' || ((o).payload ->> 'net_cents') from (select pg_temp.row_of('a') o) x), '14167 28333', 'the seller is told the price before VAT and the amount before VAT');
select is((select (o).payload #> '{lines,0,price_with_vat}' from (select pg_temp.row_of('a') o) x), '{"cents": 17000, "percent": "20"}', 'and beside it the price as it was typed');
select is(pg_temp.sale('a'), '2 170 gross: 28333 34000', 'the seller''s order has the price with VAT and comes to 340.00');
select is(pg_temp.stands('a'), 'in_sync', 'the two orders are equal once it is confirmed');
select is(pg_temp.said('a'), 'nothing', 'and nobody is asked for a change');
select is(pg_temp.receive('a', 1, '2'), 'received', 'the two arrive');
select is(pg_temp.bill('a'), 'true 28333', 'the seller''s amounts agree with the order to the cent');
select is(pg_temp.stands('a'), 'in_sync', 'and the orders stay equal');

-- ── what the seller changes ──
do $do$ begin perform pg_temp.ordered('b', jsonb_build_array(pg_temp.buys('Chair', '2', 17000), pg_temp.buys('Lamp', '3', 1999))); end $do$;
create or replace function pg_temp.id_of(p_k text, p_text text) returns int language sql as $f$
  select right(e ->> 'line_id', 12)::int - 581430000 from public.customer_order_revisions r, jsonb_array_elements(r.lines) e
   where r.order_id = (pg_temp.row_of(p_k)).sales_order_id and r.status = 'confirmed' and r.superseded_at is null and e ->> 'description' = p_text
$f$;
-- the seller changes the line with this text and the buyer agrees; what the seller was told, how the two stand, and the buyer's order
create or replace function pg_temp.changed(p_k text, p_text text, p_fields jsonb) returns text language plpgsql as $f$
declare s uuid := (pg_temp.row_of(p_k)).sales_order_id; r public.customer_order_revisions; a text;
begin
  perform pg_temp.must(pg_temp.as_user(1, format('select public.amend_customer_order_v1(%L, %L)::text', pg_temp.u(101), s)));
  select * into r from public.customer_order_revisions where order_id = s and status = 'draft';
  perform pg_temp.must(pg_temp.as_user(1, format('select public.save_customer_order_draft_v1(%L, %L, %s, %L, %L, %L, '''', '''', %L)::text', pg_temp.u(101), s, r.draft_version, pg_temp.u(301), r.ordered_on, r.requested_on,
    (select jsonb_agg(case when e ->> 'description' = p_text then e || p_fields else e end order by i) from jsonb_array_elements(r.lines) with ordinality x(e, i)
      where p_fields is not null or e ->> 'description' <> p_text))));
  perform pg_temp.must(pg_temp.confirm(p_k));
  a := pg_temp.answer(2, 102, p_k, 'seller');
  if a like 'ERR%' then return a; end if;
  return concat_ws(' | ', pg_temp.stands(p_k), pg_temp.purchase(p_k));
end $f$;
select is(pg_temp.stands('b'), 'in_sync', 'an order of two lines is equal too');
select is(pg_temp.changed('b', 'Chair', '{"quantity": "3"}'), 'in_sync | 3 17000 gross, 3 1999 gross: 47498 56997', 'the same price and another quantity: the line keeps its price as typed');
select is(pg_temp.changed('b', 'Chair', '{"unit_price": "180"}'), 'in_sync | 3 18000 gross, 3 1999 gross: 49998 59997', 'another price with VAT is taken as it was typed');
select is(pg_temp.changed('b', 'Lamp', null), 'in_sync | 3 18000 gross: 45000 54000', 'a line taken out leaves the order');
select is(pg_temp.changed('b', 'Chair', '{"unit_price": "145", "basis": "net"}'), 'in_sync | 3 14500 net: 43500 52200', 'a price before VAT is one before VAT in the buyer''s order');
select is(pg_temp.changed('b', 'Chair', '{"unit_price": "170.01", "basis": "gross"}'), 'in_sync | 3 17001 gross: 42503 51003', 'and a price with VAT is one with VAT again');

-- ── another VAT rate at the seller ──
do $do$ begin perform pg_temp.ordered('c', jsonb_build_array(pg_temp.buys('Book', '2', 17000, '10'))); end $do$;
select is(pg_temp.sale('c') || ' ' || pg_temp.stands('c'), '2 154.55 net: 30910 37092 in_sync', 'a seller whose rate is another one is told the price before VAT, and the order is not held up by the cent');
do $do$ begin perform pg_temp.ordered('d', jsonb_build_array(pg_temp.buys('Chair', '2', 17000))); end $do$;
select is(pg_temp.changed('d', 'Chair', format('{"vat_rate_id": "%s"}', pg_temp.u(314))::jsonb), 'in_sync | 2 15455 net: 30910 37092', 'another rate under the same price with VAT is another price before VAT: the buyer is asked');

-- ── what the buyer wishes ──
do $do$ begin perform pg_temp.ordered('e', jsonb_build_array(pg_temp.buys('Chair', '2', 17000))); perform pg_temp.must(pg_temp.wish('e', jsonb_build_array(pg_temp.want('e', 1, '5')))); end $do$;
select is((select (c).payload ->> 'net_cents' from (select pg_temp.change('e', 'buyer') c) x), '70833', 'a wish says the amount of the order as it would be');
do $do$ begin perform pg_temp.must(pg_temp.answer(1, 101, 'e', 'buyer')); perform pg_temp.must(pg_temp.confirm('e')); end $do$;
select is(concat_ws(' | ', pg_temp.stands('e'), pg_temp.sale('e'), pg_temp.purchase('e')), 'in_sync | 5 170 gross: 70833 85000 | 5 17000 gross: 70833 85000', 'five of them, at the price as typed, on both sides');

-- ── a limit measures the change ──
select is((select public.interworkspace_weigh(o, 'seller', jsonb_set(jsonb_set(f.terms, '{lines,0,quantity}', '"6"'), '{net_cents}', '85000'), '{"percent": 500, "cents": 10000000}') ->> 'asks'
  from (select pg_temp.row_of('e') o) x cross join lateral public.interworkspace_firm(x.o, 'seller') f), null, 'a limit measures an order of prices with VAT');

-- ── the rest is closed ──
do $do$ begin perform pg_temp.ordered('f', jsonb_build_array(pg_temp.buys('Stool', '5', 1999))); perform pg_temp.receive('f', 1, '3');
  perform pg_temp.must(pg_temp.buyer_does('f', 'close_purchase_order_rest_v1', 'Three will do')); perform pg_temp.must(pg_temp.answer(1, 101, 'f', 'buyer')); perform pg_temp.must(pg_temp.confirm('f')); end $do$;
select is(concat_ws(' | ', pg_temp.stands('f'), pg_temp.sale('f'), pg_temp.bill('f')), 'in_sync | 3 19.99 gross: 4998 5997 | true 4998', 'the seller keeps what arrived, and its bill agrees');

-- ── a quote whose price has the VAT in it ──
create or replace function pg_temp.offered(p_k text, p_lines jsonb) returns text language plpgsql as $f$
begin perform pg_temp.joined(p_k, p_lines); return concat_ws(' | ', pg_temp.stands(p_k), pg_temp.sale(p_k), pg_temp.purchase(p_k));
exception when others then return sqlerrm; end $f$;
select is(pg_temp.offered('g', jsonb_build_array(pg_temp.line(1, 'Table', '2', '170', 'piece', '{"basis": "gross"}'))), 'in_sync | 2 170 gross: 28333 34000 | 2 17000 gross: 28333 34000', 'an accepted quote gives the buyer the same price with VAT');
select is(pg_temp.offered('h', jsonb_build_array(pg_temp.line(1, 'Table', '2', '170', 'piece', '{"basis": "net"}'))), 'in_sync | 2 170 net: 34000 40800 | 2 17000 net: 34000 34000', 'and a price before VAT stays one');

-- ── a rate the buyer does not have, and a line the seller adds ──
do $do$ begin insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from) values (pg_temp.u(315), pg_temp.u(101), 'Reduced 5.5 %', 5.5, 'S', false, true, '2000-01-01') on conflict do nothing;
  delete from public.vat_rates where workspace_id = pg_temp.u(102) and percent = 5.5; end $do$;
select is(pg_temp.offered('i', jsonb_build_array(pg_temp.line(1, 'Bread', '2', '170', 'piece', format('{"basis": "gross", "vat_rate_id": "%s"}', (select r.id from public.vat_rates r where r.workspace_id = pg_temp.u(101) and r.percent = 5.5 limit 1))::jsonb))),
  'in_sync | 2 170 gross: 32227 34000 | 2 16114 net: 32228 32228', 'a buyer without that rate has the price before VAT, and the cent holds up nobody');
create or replace function pg_temp.adds(p_k text, p_line jsonb) returns text language plpgsql as $f$
declare s uuid := (pg_temp.row_of(p_k)).sales_order_id; r public.customer_order_revisions; a text;
begin
  perform pg_temp.must(pg_temp.as_user(1, format('select public.amend_customer_order_v1(%L, %L)::text', pg_temp.u(101), s)));
  select * into r from public.customer_order_revisions where order_id = s and status = 'draft';
  perform pg_temp.must(pg_temp.as_user(1, format('select public.save_customer_order_draft_v1(%L, %L, %s, %L, %L, %L, '''', '''', %L)::text', pg_temp.u(101), s, r.draft_version, pg_temp.u(301), r.ordered_on, r.requested_on, r.lines || p_line)));
  perform pg_temp.must(pg_temp.confirm(p_k));
  a := pg_temp.answer(2, 102, p_k, 'seller');
  return case when a like 'ERR%' then a else concat_ws(' | ', pg_temp.stands(p_k), pg_temp.purchase(p_k)) end;
end $f$;
select is(pg_temp.adds('e', pg_temp.line(9, 'Cover', '3', '19.99', 'piece', '{"basis": "gross"}')), 'in_sync | 5 17000 gross, 3 1999 gross: 75831 90997', 'a line the seller adds has its price with VAT');

-- ── many pieces at a small price: the rounded price a piece comes to another amount ──
do $do$ begin perform pg_temp.ordered('j', jsonb_build_array(pg_temp.buys('Screw', '1000', 2)), false); end $do$;
do $do$ declare s uuid := (pg_temp.row_of('j')).sales_order_id; r public.customer_order_revisions; begin
  select * into r from public.customer_order_revisions where order_id = s and status = 'draft';
  perform pg_temp.must(pg_temp.as_user(1, format('select public.save_customer_order_draft_v1(%L, %L, %s, %L, %L, %L, '''', '''', %L)::text', pg_temp.u(101), s, r.draft_version, pg_temp.u(301), r.ordered_on, r.requested_on,
    (select jsonb_agg(e || '{"unit_price": "0.02", "basis": "net"}') from jsonb_array_elements(r.lines) e))));
  perform pg_temp.must(pg_temp.confirm('j')); end $do$;
select is(concat_ws(' | ', pg_temp.stands('j'), pg_temp.said('j')), 'pending_buyer | seller 1 revise pending', 'a seller that names no price with VAT comes to 20.00 instead of 16.67: the buyer is asked');
select is((select concat_ws(' ', public.interworkspace_weigh(o, 'seller', c.payload, '{"percent": 5, "cents": 100000}') ->> 'asks', public.interworkspace_weigh(o, 'seller', c.payload, '{"percent": 50, "cents": 100000}') ->> 'was',
  coalesce(public.interworkspace_weigh(o, 'seller', c.payload, '{"percent": 50, "cents": 100000}') ->> 'asks', 'within')) from (select pg_temp.row_of('j') o) x cross join lateral pg_temp.change('j', 'seller') c), 'total within', 'the limit of the buyer measures the two amounts');
do $do$ begin perform pg_temp.must(pg_temp.answer(2, 102, 'j', 'seller')); end $do$;
select is(concat_ws(' | ', pg_temp.stands('j'), pg_temp.purchase('j')), 'in_sync | 1000 2 net: 2000 2400', 'confirmed, the line has the price before VAT and both agree');
do $do$ begin perform pg_temp.ordered('k', jsonb_build_array(pg_temp.buys('Screw', '1000', 2))); end $do$;
select is(concat_ws(' | ', pg_temp.stands('k'), pg_temp.sale('k')), 'in_sync | 1000 0.02 gross: 1667 2000', 'with the price as typed on both sides nothing differs');
select is(pg_temp.changed('k', 'Screw', format('{"vat_rate_id": "%s"}', pg_temp.u(314))::jsonb), 'diverged terms | 1000 2 gross: 1667 2000', 'a rate the line of the buyer does not have, over many pieces: its order is not written');
select is(pg_temp.changed('k', 'Screw', '{"unit_price": "0.02", "basis": "net"}'), 'in_sync | 1000 2 net: 2000 2400', 'and a price before VAT of the seller brings the two together');
select is(pg_temp.offered('l', jsonb_build_array(pg_temp.line(1, 'Nail', '1000', '0.03', 'piece', format('{"basis": "gross", "vat_rate_id": "%s"}', (select r.id from public.vat_rates r where r.workspace_id = pg_temp.u(101) and r.percent = 5.5 limit 1))::jsonb))),
  'setup: ERR DKQ19 document', 'a buyer without the rate of a quote does not get another amount than the one it accepted');

-- ── each price with VAT is measured by itself, whatever the price before VAT beside it says ──
do $do$ begin perform pg_temp.ordered('n', jsonb_build_array(pg_temp.buys('Shelf', '2', 17000), pg_temp.buys('Board', '2', 17000))); end $do$;
create function pg_temp.dearer(p_first int, p_second int) returns jsonb language sql as $f$
  select public.interworkspace_weigh(o, 'seller', jsonb_set(c.terms, '{net_cents}', (select to_jsonb(sum(public.interworkspace_line_net(e))) from jsonb_array_elements(c.terms -> 'lines') e)), '{"percent": 10}')
    from (select pg_temp.row_of('n') o) x cross join lateral public.interworkspace_firm(x.o, 'seller') f
   cross join lateral (select jsonb_set(jsonb_set(f.terms, '{lines,0,price_with_vat,cents}', to_jsonb(p_first)), '{lines,1,price_with_vat,cents}', to_jsonb(p_second)) as terms) c
$f$;
select is(pg_temp.dearer(27000, 7000) - 'percent', '{"asks": "price", "line": "Shelf", "was": 14167, "now": 22500, "over": "percent"}', 'a dearer line is not made up for by a cheaper one');
select is(pg_temp.dearer(17500, 16500) ->> 'asks', null, 'within the limit nobody is asked');

select * from finish();
rollback;
