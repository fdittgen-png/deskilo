-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A change of a linked order is taken over by itself only within the limit its link gives, measured against the order as it was
-- first sent. All else waits for a person, who reads why.
-- Sessions of both owners, of the members who switched it on, an assistant and a third business. Rolled back.
begin;
select plan(48);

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
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'partner-' || n || '@deskilo.test', '',
       now(), now(), now() from generate_series(1, 6) n;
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
    (select jsonb_agg(case when p_line is null or e ->> 'line_id' = pg_temp.u(p_line)::text then e || p_fields else e end order by i) from jsonb_array_elements(r.lines) with ordinality x(e, i)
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
-- a bill of the buyer for its order, handed in; its state then set
create or replace function pg_temp.bill(p_k text, p_id int, p_ref text) returns void language plpgsql as $f$
begin
  insert into public.purchase_documents (id, workspace_id, kind, supplier_id, original_reference, currency, submitter_member_id, payer_kind, purchase_order_id)
  values (pg_temp.u(p_id), pg_temp.u(102), 'bill', pg_temp.u(401), p_ref, 'EUR', pg_temp.u(202), 'unpaid', (pg_temp.row_of(p_k)).purchase_order_id);
  update public.purchase_documents set state = 'pending' where id = pg_temp.u(p_id);
end $f$;
create or replace function pg_temp.flag(p_ws int, p_key text, p_on boolean) returns void language sql as $f$
  update public.workspaces set feature_flags = feature_flags || jsonb_build_object(p_key, p_on) where id = pg_temp.u(p_ws)
$f$;
create or replace function pg_temp.waits(n int, p_ws int) returns text language sql as $f$
  select coalesce((select e #>> '{orders,count}' from jsonb_array_elements(pg_temp.as_user(n, 'select public.my_waiting_v1()::text')::jsonb) e where e ->> 'workspace_id' = pg_temp.u(p_ws)::text), 'none')
$f$;
create or replace function pg_temp.books() returns text language sql as $f$
  select concat_ws('|', (select count(*) from public.invoices where workspace_id in (pg_temp.u(101), pg_temp.u(102))), (select count(*) from public.ledger_entries where workspace_id in (pg_temp.u(101), pg_temp.u(102))),
    (select count(*) from public.purchase_obligations where workspace_id in (pg_temp.u(101), pg_temp.u(102))), (select count(*) from public.events where workspace_id in (pg_temp.u(101), pg_temp.u(102))))
$f$;
create temp table money as select pg_temp.books() as before;

insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values (pg_temp.u(206), pg_temp.u(101), pg_temp.u(6), false, true, 'active', '2026-01-01');
insert into public.profiles (id, first_name, last_name) values (pg_temp.u(3), 'Nora', 'Vidal'), (pg_temp.u(6), 'Paul', 'Serre')
  on conflict (id) do update set first_name = excluded.first_name, last_name = excluded.last_name;
-- user n switches the setting of a link of p_ws
create or replace function pg_temp.switch(n int, p_ws int, p_link int, p_on boolean, p_client boolean default false) returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.set_counterpart_auto_v1(%L, %L, %L, gen_random_uuid())::text', pg_temp.u(p_ws), pg_temp.u(p_link), p_on), p_client)
$f$;
-- what each side's list of links says of the setting
create or replace function pg_temp.set_at(p_side text) returns text language sql as $f$
  select concat_ws(' ', e ->> 'auto_accept', case when e ->> 'auto_accept_since' is not null then 'since' end, e ->> 'auto_accept_by') from jsonb_array_elements(pg_temp.must(case p_side
    when 'seller' then pg_temp.as_user(1, format('select public.billing_party_links_v1(%L)::text', pg_temp.u(101)))
    else pg_temp.as_user(2, format('select public.party_links_v1(%L, ''supplier'')::text', pg_temp.u(102))) end)) e where coalesce(e ->> 'id', e ->> 'link_id') in (pg_temp.u(501)::text, pg_temp.u(502)::text)
$f$;
-- the buyer sends a purchase order of one line and proposes it; the seller confirms an order of one line and proposes it
create or replace function pg_temp.buys(p_k text, p_text text, p_qty text, p_price int, p_request uuid default gen_random_uuid()) returns text language plpgsql as $f$
declare o uuid; a text;
begin
  o := (pg_temp.must(pg_temp.as_user(2, format('select public.save_purchase_order_v1(%L, gen_random_uuid(), 0, %L)::text', pg_temp.u(102), jsonb_build_object('supplier_id', pg_temp.u(401), 'currency', 'EUR',
    'lines', jsonb_build_array(jsonb_build_object('description', p_text, 'quantity', p_qty, 'unit', 'piece', 'unit_price_cents', p_price)))))) ->> 'id')::uuid;
  perform pg_temp.must(pg_temp.as_user(2, format('select public.mark_purchase_order_sent_v1(%L, %L, 1, gen_random_uuid())::text', pg_temp.u(102), o)));
  a := pg_temp.as_user(2, format('select public.propose_counterpart_v1(%L, ''purchase_order'', %L, %L, 2, %L)::text', pg_temp.u(102), o, pg_temp.u(101), p_request));
  insert into t values (p_k, (pg_temp.must(a) ->> 'id')::uuid);
  return a::jsonb ->> 'state';
end $f$;
create or replace function pg_temp.sells(p_k text, p_line jsonb) returns text language plpgsql as $f$
declare o uuid; a text;
begin
  o := (pg_temp.must(pg_temp.as_user(1, format('select public.save_customer_order_draft_v1(%L, null, null, %L, %L, null, '''', '''', %L)::text', pg_temp.u(101), pg_temp.u(301), pg_temp.today(), jsonb_build_array(p_line)))) ->> 'order_id')::uuid;
  perform pg_temp.must(pg_temp.as_user(1, format('select public.confirm_customer_order_v1(%L, %L, 1, %s)::text', pg_temp.u(101), o, (select r.draft_version from public.customer_order_revisions r where r.order_id = o))));
  a := pg_temp.as_user(1, format('select public.propose_counterpart_v1(%L, ''sales_order'', %L, %L, 1, gen_random_uuid())::text', pg_temp.u(101), o, pg_temp.u(102)));
  insert into t values (p_k, (pg_temp.must(a) ->> 'id')::uuid);
  return a::jsonb ->> 'state';
end $f$;
-- whether a side reads that the order, or its answer to the last change of the other, was taken over by itself
create or replace function pg_temp.marked(n int, p_ws int, p_k text) returns text language sql as $f$
  select concat_ws(' ', coalesce(r ->> 'automatic', '-'), coalesce((select string_agg(coalesce(e ->> 'automatic', '-'), ',') from jsonb_array_elements((r -> 'changes') || (r -> 'answered')) e), 'none')) from (select pg_temp.reads(n, p_ws, p_k) as r) x
$f$;
-- who answered the proposal, and who the changes, by their numbers in the test
create or replace function pg_temp.who(p_k text) returns text language sql as $f$
  select concat_ws(' ', coalesce(right((pg_temp.row_of(p_k)).answered_by::text, 3), '-'), (select string_agg(coalesce(right(c.agreed_by::text, 3), '-'), ',' order by c.made_at) from public.interworkspace_changes c where c.order_id = (pg_temp.row_of(p_k)).id))
$f$;

-- user n sets the limit of a link of p_ws: a percent, an amount in cents, null for none
create or replace function pg_temp.limited(n int, p_ws int, p_link int, p_percent numeric, p_cents bigint, p_client boolean default false) returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.set_counterpart_limit_v1(%L, %L, %L, %L, gen_random_uuid())::text', pg_temp.u(p_ws), pg_temp.u(p_link), p_percent, p_cents), p_client)
$f$;
create or replace function pg_temp.buyer_limit(p_percent numeric, p_cents bigint) returns void language plpgsql as $f$ begin perform pg_temp.must(pg_temp.limited(2, 102, 502, p_percent, p_cents)); end $f$;
-- the seller sells a line at a price and the buyer has its draft of it; then the price or more changes: how the change stands
create or replace function pg_temp.sold_then(p_k text, p_line jsonb, p_fields jsonb) returns text language plpgsql as $f$
begin
  perform pg_temp.sells(p_k, p_line);
  return pg_temp.then_sets(p_k, p_line, p_fields);
end $f$;
create or replace function pg_temp.then_sets(p_k text, p_line jsonb, p_fields jsonb) returns text language plpgsql as $f$
begin
  perform pg_temp.must(pg_temp.sets(p_k, right(p_line ->> 'line_id', 6)::int - 400000, p_fields));
  return (select c.state from public.interworkspace_changes c where c.order_id = (pg_temp.row_of(p_k)).id and c.side = 'seller' order by c.number desc limit 1);
end $f$;
-- the seller adds a line to its confirmed order
create or replace function pg_temp.adds(p_k text, p_line jsonb) returns text language plpgsql as $f$
declare s uuid := (pg_temp.row_of(p_k)).sales_order_id; r public.customer_order_revisions;
begin
  perform pg_temp.must(pg_temp.as_user(1, format('select public.amend_customer_order_v1(%L, %L)::text', pg_temp.u(101), s)));
  select * into r from public.customer_order_revisions where order_id = s and status = 'draft';
  perform pg_temp.must(pg_temp.as_user(1, format('select public.save_customer_order_draft_v1(%L, %L, %s, %L, %L, %L, '''', '''', %L)::text', pg_temp.u(101), s, r.draft_version, pg_temp.u(301),
    r.ordered_on, r.requested_on, r.lines || jsonb_build_array(p_line))));
  return pg_temp.confirm(p_k);
end $f$;
-- why the waiting change of a side asks, as the side that answers reads it: '-' when it says nothing
create or replace function pg_temp.why(p_k text, n int default 2, p_ws int default 102) returns text language sql as $f$
  select coalesce((select concat_ws(' ', l ->> 'asks', l ->> 'line', l ->> 'was', l ->> 'now', l ->> 'over', l ->> 'percent' || '%', l ->> 'cents' || 'c') from jsonb_array_elements(pg_temp.reads(n, p_ws, p_k) -> 'changes') e
    cross join lateral (select e -> 'limits') x(l) where l is not null), '-')
$f$;
create or replace function pg_temp.weighs(p_k text, p_add jsonb, p_limit jsonb) returns text language sql as $f$
  select public.interworkspace_weigh(pg_temp.row_of(p_k), 'seller', (pg_temp.row_of(p_k)).payload || p_add, p_limit) ->> 'asks'
$f$;
create or replace function pg_temp.limit_at(p_side text) returns text language sql as $f$
  select concat_ws(' ', e ->> 'auto_limit_percent', e ->> 'auto_limit_cents' || 'c', case when (e ->> 'auto_limit_notice')::boolean then 'notice' end) from jsonb_array_elements(pg_temp.must(case p_side
    when 'seller' then pg_temp.as_user(1, format('select public.billing_party_links_v1(%L)::text', pg_temp.u(101)))
    else pg_temp.as_user(2, format('select public.party_links_v1(%L, ''supplier'')::text', pg_temp.u(102))) end)) e where coalesce(e ->> 'id', e ->> 'link_id') in (pg_temp.u(501)::text, pg_temp.u(502)::text)
$f$;

-- A step whose answer an assertion below reads is not held to succeed: without the weighing the file still runs to its end.
update public.workspaces set role_permissions = '{"admin": ["issueInvoices"], "member": ["managePurchases"]}' where id = pg_temp.u(102);
-- ── without a limit ──
do $do$ begin perform pg_temp.must(pg_temp.switch(3, 102, 502, true)); perform pg_temp.sells('first', pg_temp.line(11, 'Oak desk', '5', '100')); perform pg_temp.must(pg_temp.sets('first', 11, '{"unit_price": "150"}')); end $do$;
select is(pg_temp.said('first') || ' ' || pg_temp.bought('first'), 'seller 1 revise pending draft 1: 1 Oak desk 5 10000', 'EUR 500 becomes EUR 750: a person is asked');
select is(pg_temp.why('first') || ' ' || pg_temp.limit_at('buyer'), 'no_limit ', 'switched on by an app that knows no limit it asks about every change, and says so');
select is(pg_temp.sold_then('cent', pg_temp.line(12, 'Lamp', '1', '20'), '{"unit_price": "20.01"}'), 'pending', 'even about a cent');
do $do$ declare r public.customer_order_revisions; s uuid; begin
  perform pg_temp.sells('day', pg_temp.line(13, 'Rug', '1', '50')); s := (pg_temp.row_of('day')).sales_order_id;
  perform pg_temp.must(pg_temp.as_user(1, format('select public.amend_customer_order_v1(%L, %L)::text', pg_temp.u(101), s)));
  select * into r from public.customer_order_revisions where order_id = s and status = 'draft';
  perform pg_temp.must(pg_temp.as_user(1, format('select public.save_customer_order_draft_v1(%L, %L, %s, %L, %L, %L, '''', '''', %L)::text', pg_temp.u(101), s, r.draft_version, pg_temp.u(301), r.ordered_on, pg_temp.today() + 9, r.lines)));
  perform pg_temp.must(pg_temp.confirm('day'));
end $do$;
select is(pg_temp.said('day') || ' ' || pg_temp.bought('day'), 'seller 1 revise applied draft 2 9: 1 Rug 1 5000', 'a change of the day alone goes on by itself');
do $do$ begin perform pg_temp.must(pg_temp.seller_cancels('day')); end $do$;
select is(pg_temp.said('day'), 'seller 1 revise applied, seller 2 cancel applied', 'and so does a cancellation');

-- ── the setting ──
select is(pg_temp.limited(3, 101, 501, 5, null) || pg_temp.limited(5, 103, 502, 5, null) || pg_temp.limited(2, 102, 502, 5, null, true), 'ERR DKN01ERR DKQ01ERR DKN01', 'nobody of another business sets it, nor an assistant');
update public.workspaces set role_permissions = '{"admin": ["issueInvoices"], "member": []}' where id = pg_temp.u(102);
select is(pg_temp.limited(3, 102, 502, 5, null), 'ERR DKN01', 'nor whoever may not purchase');
update public.workspaces set role_permissions = '{"admin": ["issueInvoices"], "member": ["managePurchases"]}' where id = pg_temp.u(102);
select is(pg_temp.limited(2, 102, 502, 5.25, null) || pg_temp.limited(2, 102, 502, -1, null) || pg_temp.limited(2, 102, 502, 101, null) || pg_temp.limited(2, 102, 502, null, -1),
  'ERR DKQ06 percentERR DKQ06 percentERR DKQ06 percentERR DKQ06 cents', 'a percent has one decimal and is between 0 and 100, an amount is not below zero');
do $do$ begin perform pg_temp.must(pg_temp.limited(3, 102, 502, 2.5, 5000)); end $do$;
select is(pg_temp.limit_at('buyer') || ' | ' || pg_temp.limit_at('seller'), '2.5 5000c | ', 'whoever may purchase sets it, and it is read at that link alone');
do $do$ begin perform pg_temp.must(pg_temp.switch(3, 102, 502, false)); end $do$;
select is((pg_temp.must(pg_temp.switch(3, 102, 502, true)) - '{auto_accept_since,auto_accept_by,link_id}'::text[]) || jsonb_build_object('read', pg_temp.limit_at('buyer')),
  '{"side": "buyer", "auto_accept": true, "auto_limit_percent": 2.5, "auto_limit_cents": 5000, "read": "2.5 5000c"}'::jsonb, 'an app that sends the switch alone keeps the limits, off and on');

-- ── the percent ──
do $do$ begin perform pg_temp.buyer_limit(5, null); end $do$;
select is(pg_temp.sold_then('in', pg_temp.line(21, 'Desk', '5', '100'), '{"unit_price": "104"}') || ' ' || pg_temp.bought('in') || ' ' || pg_temp.stands('in'), 'applied draft 2: 1 Desk 5 10400 in_sync', 'within the limit it is taken over');
select is((pg_temp.reads(2, 102, 'in') #> '{answered,0,limits}')::text || coalesce(pg_temp.reads(1, 101, 'in') #>> '{answered,0,limits}', ' -'), '{"percent": 5} -', 'its history says within which limit, to the side that took it alone');
select is(pg_temp.sold_then('at', pg_temp.line(22, 'Desk', '5', '100'), '{"unit_price": "105"}') || pg_temp.sold_then('over', pg_temp.line(23, 'Desk', '5', '100'), '{"unit_price": "105.01"}'), 'appliedpending', 'exactly at the limit too, a cent more is asked about');
select is(pg_temp.sold_then('low', pg_temp.line(24, 'Desk', '5', '100'), '{"unit_price": "95"}') || pg_temp.sold_then('lower', pg_temp.line(25, 'Desk', '5', '100'), '{"unit_price": "94.99"}'), 'appliedpending', 'downwards as upwards');
select is(pg_temp.sold_then('big', pg_temp.line(26, 'Desk', '5', '100'), '{"unit_price": "150"}') || ' ' || pg_temp.why('big') || ' ' || pg_temp.why('big', 1, 101), 'pending total 50000 75000 percent 5% -', 'whoever is asked reads from what to what the total goes and which limit that passes; the other side does not');
do $do$ begin perform pg_temp.buyer_limit(10, null); perform pg_temp.sells('creep', pg_temp.line(31, 'Desk', '1', '100')); end $do$;
select is(pg_temp.then_sets('creep', pg_temp.line(31, '', '', ''), '{"unit_price": "104"}') || ' ' || pg_temp.then_sets('creep', pg_temp.line(31, '', '', ''), '{"unit_price": "108"}') || ' ' || pg_temp.then_sets('creep', pg_temp.line(31, '', '', ''), '{"unit_price": "112"}')
  || ' ' || pg_temp.then_sets('creep', pg_temp.line(31, '', '', ''), '{"unit_price": "116"}') || ' ' || pg_temp.then_sets('creep', pg_temp.line(31, '', '', ''), '{"unit_price": "120"}'), 'applied applied pending pending pending', 'of five changes of 4 percent each the third is asked about');
do $do$ begin perform (pg_temp.answer(2, 102, 'creep', 'seller')); end $do$;
select is(pg_temp.bought('creep') || ' ' || pg_temp.then_sets('creep', pg_temp.line(31, '', '', ''), '{"unit_price": "121"}') || ' ' || pg_temp.why('creep'), 'draft 4: 1 Desk 1 12000 pending total 10000 12100 percent 10%', 'what a person took over is no new measure: the order as it was sent stays it');
select is(pg_temp.sold_then('swap', pg_temp.line(32, 'Chair', '10', '50'), '{"unit_price": "100", "quantity": "5"}') || ' ' || pg_temp.why('swap'), 'pending price Chair 5000 10000 percent 10%', 'a higher price with a smaller quantity that gives the same total is seen');
do $do$ begin perform pg_temp.buyer_limit(0, null); end $do$;
select is(pg_temp.sold_then('zero', pg_temp.line(33, 'Chair', '1', '100'), '{"unit_price": "100.01"}') || ' ' || pg_temp.why('zero'), 'pending total 10000 10001 percent 0%', '0 percent takes nothing over that costs otherwise');

-- ── what no limit takes over ──
do $do$ begin perform pg_temp.buyer_limit(100, 100000000); end $do$;
do $do$ begin perform pg_temp.sells('new', pg_temp.line(41, 'Desk', '5', '100')); perform pg_temp.must(pg_temp.adds('new', pg_temp.line(42, 'Pin', '1', '0.01'))); end $do$;
select is(pg_temp.said('new') || ' ' || pg_temp.why('new'), 'seller 1 revise pending line_new Pin 100% 100000000c', 'a new line of a cent');
do $do$ begin perform pg_temp.joined('gone', jsonb_build_array(pg_temp.line(43, 'Desk', '5', '100'), pg_temp.line(44, 'Pin', '1', '0.01'))); perform pg_temp.must(pg_temp.sets('gone', 44, null)); end $do$;
select is(pg_temp.said('gone') || ' ' || pg_temp.why('gone'), 'seller 1 revise pending line_gone Pin 100% 100000000c', 'a line that goes');
do $do$ begin perform (pg_temp.answer(2, 102, 'gone', 'seller')); perform pg_temp.must(pg_temp.adds('gone', pg_temp.line(44, 'Pin', '1', '0.01'))); end $do$;
select is(pg_temp.said('gone') || ' ' || pg_temp.why('gone'), 'seller 1 revise applied, seller 2 revise pending line_new Pin 100% 100000000c', 'and does not come back by itself once a person let it go');
select is(pg_temp.sold_then('text', pg_temp.line(45, 'Oak desk', '5', '100'), '{"description": "Pine desk"}') || ' ' || pg_temp.why('text'), 'pending thing Pine desk 100% 100000000c', 'a line that says another thing');
select is(pg_temp.sold_then('unit', pg_temp.line(46, 'Oak desk', '5', '100'), '{"unit": {"code": "box", "label": "box"}}') || ' ' || pg_temp.why('unit'), 'pending thing Oak desk 100% 100000000c', 'another unit');
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values (pg_temp.u(421), pg_temp.u(101), 'Polo', 900, true, 'piece', 'none', true);
insert into public.item_variants (id, workspace_id, item_id, canonical, active) values (pg_temp.u(451), pg_temp.u(101), pg_temp.u(421), 'red', true), (pg_temp.u(452), pg_temp.u(101), pg_temp.u(421), 'blue', true);
insert into public.item_dimensions (id, workspace_id, name) values (pg_temp.u(473), pg_temp.u(101), 'Colour');
insert into public.item_dimension_values (id, workspace_id, dimension_id, label) values (pg_temp.u(483), pg_temp.u(101), pg_temp.u(473), 'Red'), (pg_temp.u(484), pg_temp.u(101), pg_temp.u(473), 'Blue');
insert into public.item_variant_values (workspace_id, variant_id, dimension_id, value_id) values (pg_temp.u(101), pg_temp.u(451), pg_temp.u(473), pg_temp.u(483)), (pg_temp.u(101), pg_temp.u(452), pg_temp.u(473), pg_temp.u(484));
select is(pg_temp.sold_then('variant', pg_temp.line(47, 'Polo', '5', '9', 'piece', jsonb_build_object('supply', 'goods', 'item_id', pg_temp.u(421), 'variant_id', pg_temp.u(451))), jsonb_build_object('variant_id', pg_temp.u(452))) || ' ' || pg_temp.why('variant'),
  'pending thing Polo 100% 100000000c', 'another variant of the item');
select is(pg_temp.sold_then('red', pg_temp.line(48, 'Polo', '5', '9', 'piece', jsonb_build_object('supply', 'goods', 'item_id', pg_temp.u(421), 'variant_id', pg_temp.u(451))), '{"quantity": "6"}'), 'applied', 'while more of the same variant is within it');
select is(concat_ws(' ', pg_temp.weighs('at', '{"currency": "CHF"}', '{"percent": 100}'), pg_temp.weighs('at', '{"payment_account": "FR76"}', '{"percent": 100}'), pg_temp.weighs('at', '{"net_cents": "much"}', '{"percent": 100}'),
  pg_temp.weighs('at', '{"net_cents": null}', '{"percent": 100}')), 'currency unknown unknown unknown', 'another currency, an account to pay to and what cannot be compared');

select is(concat_ws(' ', pg_temp.weighs('at', '{"net_cents": 50001}', '{"percent": 100}'), coalesce(pg_temp.weighs('at', '{"net_cents": 50000}', '{"percent": 100}'), '-')), 'unknown -', 'a total that its own lines do not give');

-- ── the amount ──
do $do$ begin perform pg_temp.buyer_limit(null, 1000); end $do$;
select is(pg_temp.sold_then('a1', pg_temp.line(51, 'Desk', '1', '100'), '{"unit_price": "110"}') || pg_temp.sold_then('a2', pg_temp.line(52, 'Desk', '1', '100'), '{"unit_price": "89.99"}') || ' ' || pg_temp.why('a2'), 'appliedpending total 10000 8999 cents 1000c', 'an amount alone: up to it, upwards and downwards');
do $do$ begin perform pg_temp.buyer_limit(null, 10000); end $do$;
select is(pg_temp.sold_then('a3', pg_temp.line(56, 'Chair', '10', '50'), '{"unit_price": "100", "quantity": "5"}') || ' ' || pg_temp.why('a3'), 'pending price Chair 5000 10000 cents 10000c', 'an amount alone sees the same total of a higher price and a smaller quantity too');
select is(pg_temp.sold_then('a4', pg_temp.line(57, 'Chair', '10', '50'), '{"unit_price": "40", "quantity": "15"}') || ' ' || pg_temp.why('a4'), 'pending quantity Chair 10 15 cents 10000c', 'and what more of a line comes to at the price it was sent with');
select is(pg_temp.sold_then('a5', pg_temp.line(58, 'Chair', '10', '50'), '{"unit_price": "60", "quantity": "8"}') || pg_temp.sold_then('a6', pg_temp.line(59, 'Chair', '10', '50'), '{"unit_price": "60.01", "quantity": "8"}') || pg_temp.sold_then('a7', pg_temp.line(60, 'Chair', '10', '50'), '{"unit_price": "39.99", "quantity": "12"}'),
  'appliedpendingpending', 'each of the two up to the amount, upwards and downwards');
do $do$ begin perform pg_temp.buyer_limit(50, 1000); end $do$;
select is(pg_temp.sold_then('b1', pg_temp.line(53, 'Desk', '1', '100'), '{"unit_price": "110"}') || pg_temp.sold_then('b2', pg_temp.line(54, 'Desk', '1', '100'), '{"unit_price": "111"}') || pg_temp.sold_then('b3', pg_temp.line(55, 'Pin', '1', '1'), '{"unit_price": "1.51"}'),
  'appliedpendingpending', 'with both, a change has to be within each');

-- ── the seller takes over what the buyer wishes ──
do $do$ begin perform pg_temp.must(pg_temp.switch(6, 101, 501, true)); perform pg_temp.must(pg_temp.limited(6, 101, 501, 25, null)); perform pg_temp.buys('wish', 'Stool', '4', 4000); perform pg_temp.must(pg_temp.confirm('wish'));
  perform pg_temp.must(pg_temp.wish('wish', jsonb_build_array(pg_temp.want('wish', 1, '5')))); end $do$;
select is(pg_temp.sold('wish') || ' ' || (pg_temp.reads(1, 101, 'wish') #>> '{changes,0,limits}'), 'confirmed: confirmed Stool 4 40 / draft Stool 5 40 {"percent": 25}', 'a wish within the seller''s limit becomes its draft');
do $do$ begin perform pg_temp.must(pg_temp.confirm('wish')); perform pg_temp.must(pg_temp.wish('wish', jsonb_build_array(pg_temp.want('wish', 1, '6')))); end $do$;
select is(pg_temp.sold('wish') || ' ' || pg_temp.why('wish', 1, 101), 'confirmed: confirmed Stool 5 40 total 16000 24000 percent 25%', 'one more is beyond the order as it was sent, and a person of the seller reads why');
do $do$ begin perform (pg_temp.answer(1, 101, 'wish', 'buyer')); perform (pg_temp.confirm('wish')); end $do$;
select is(pg_temp.stands('wish') || ' ' || pg_temp.bought('wish'), 'in_sync sent 4: 1 Stool 6 4000', 'that person takes it over all the same');

-- a wish that waits is weighed again when the seller changes the order; it goes on waiting, whichever way that turns out
do $do$ begin perform pg_temp.buyer_limit(100, null); perform pg_temp.buys('turn', 'Stool', '4', 4000); perform pg_temp.confirm('turn'); perform pg_temp.sets('turn', null, '{"unit_price": "44"}');
  perform pg_temp.wish('turn', jsonb_build_array(pg_temp.want('turn', 1, '5'))); end $do$;
create or replace function pg_temp.turned(p_price text) returns text language plpgsql as $f$
begin
  if p_price is not null then perform pg_temp.sets('turn', null, jsonb_build_object('unit_price', p_price)); end if;
  return concat_ws(' ', (pg_temp.change('turn', 'buyer')).state, pg_temp.why('turn', 1, 101), '/', pg_temp.sold('turn'));
end $f$;
select is(pg_temp.turned(null), 'pending total 16000 22000 percent 25% / confirmed: confirmed Stool 4 44', 'a wish beyond the seller''s limit waits with its reason');
select is(pg_temp.turned('40'), 'pending 25% / confirmed: confirmed Stool 4 40', 'the seller''s new price brings it within the limit: the reason goes, and it waits all the same');
select is(pg_temp.turned('46'), 'pending total 16000 23000 percent 25% / confirmed: confirmed Stool 4 46', 'and a dearer one brings the reason back, with the newest total');

-- ── a link of before ──
do $do$ begin perform pg_temp.sells('open', pg_temp.line(61, 'Desk', '1', '100')); perform pg_temp.must(pg_temp.sets('open', 61, '{"unit_price": "900"}'));
  update public.party_links set auto_limit_percent = null, auto_limit_cents = null, auto_limit_notice = false; update public.billing_party_links set auto_accept = false, auto_accept_since = null, auto_accept_by = null, auto_limit_percent = null; end $do$;
create temp table before as select pg_temp.said('open') || pg_temp.bought('open') as said;
-- the text of the migration between BEGIN UPGRADE and END UPGRADE
update public.billing_party_links set auto_limit_percent = 0, auto_limit_notice = true where auto_accept;
update public.party_links set auto_limit_percent = 0, auto_limit_notice = true where auto_accept;
select is(pg_temp.limit_at('buyer') || ' |' || pg_temp.limit_at('seller') || '| ' || pg_temp.set_at('buyer'), '0 notice || true since Nora VIDAL', 'a link that has the switch on keeps it, with 0 percent and the notice; one that is off gets neither');
select is(pg_temp.said('open') || pg_temp.bought('open'), (select said from before), 'no open order changes by it');
do $do$ begin perform pg_temp.must(pg_temp.switch(3, 102, 502, true)); end $do$;
select is(pg_temp.limit_at('buyer'), '0 notice', 'the notice stays until somebody confirms it');
-- what What needs you says of it to user n of p_ws: the business of each link, by its source
create or replace function pg_temp.notices(n int, p_ws int) returns text language sql as $f$
  select coalesce((select string_agg(concat_ws(' ', f.key, f.value ->> 'count', (select string_agg(concat_ws(' ', l ->> 'business', case l ->> 'id' when pg_temp.u(501)::text then '501' when pg_temp.u(502)::text then '502' end,
      case l ->> 'subject' when pg_temp.u(301)::text then 'customer' when pg_temp.u(401)::text then 'supplier' end), ', ') from jsonb_array_elements(f.value -> 'links') l)), ' + ' order by f.key)
    from jsonb_each(w.said -> 'figures') f), 'nothing') || case when w.said -> 'failed' <> '[]' then ' failed ' || (w.said ->> 'failed') else '' end
    from (select pg_temp.as_user(n, format('select public.workspace_waiting_v1(%L, ''{supplierLinkLimits,customerLinkLimits}'')::text', pg_temp.u(p_ws)))::jsonb as said) w
$f$;
do $do$ begin perform pg_temp.must(pg_temp.switch(6, 101, 501, true)); update public.billing_party_links set auto_limit_notice = true; end $do$;
select is(concat_ws(' | ', pg_temp.notices(2, 102), pg_temp.notices(5, 102), pg_temp.notices(6, 101)), 'customerLinkLimits 0 + supplierLinkLimits 1 Seller 502 supplier | nothing | customerLinkLimits 1 Buyer 501 customer', 'What needs you names the business of each link with the notice, to whoever may set its limit alone');
do $do$ begin perform pg_temp.flag(102, 'interWorkspaceOrders', false); perform pg_temp.must(pg_temp.switch(6, 101, 501, false)); end $do$;
select is(concat_ws(' | ', pg_temp.notices(2, 102), pg_temp.notices(6, 101)), 'nothing | customerLinkLimits 0', 'not while linked orders are off, nor while the switch of the link is off');
do $do$ begin perform pg_temp.flag(102, 'interWorkspaceOrders', true); end $do$;
create or replace function pg_temp.confirms(n int, p_client boolean default false) returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.confirm_counterpart_limit_v1(%L, %L, gen_random_uuid())::text', pg_temp.u(102), pg_temp.u(502)), p_client)
$f$;
select is(pg_temp.confirms(5) || pg_temp.confirms(2, true) || pg_temp.confirms(3) || pg_temp.confirms(2) || pg_temp.limit_at('buyer'), 'ERR DKN01ERR DKN01{"auto_limit_percent": 0}{"auto_limit_percent": 0}0', 'whoever may set the limit confirms it, and again it changes nothing');
select is(pg_temp.notices(2, 102), 'customerLinkLimits 0 + supplierLinkLimits 0', 'and it is gone from What needs you once somebody confirmed it');
do $do$ begin update public.party_links set state = 'revoked', revoked_at = now() where id = pg_temp.u(502); end $do$;
select is(pg_temp.limited(2, 102, 502, 5, null), 'ERR DKQ22 no_link', 'a link that ended takes no limit');
select is((select count(*)::int from information_schema.routine_privileges where routine_schema = 'public' and grantee in ('PUBLIC', 'anon', 'authenticated')
  and (routine_name ~ '^interworkspace_(limit|weigh|compared)' or routine_name ~ '_counterpart_limit_v1$' and grantee <> 'authenticated')), 0, 'what weighs a change is called by the server alone');

select * from finish();
rollback;
