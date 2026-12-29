-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A business takes over by itself what its linked business sends: drafts, changes within the limits and cancellations, in the name of
-- the member who switched it on. All else waits for a person, and the sender's own command goes through.
-- Sessions of both owners, of the members who switched it on, an assistant and a third business. Rolled back.
begin;
select plan(65);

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
-- ── the switch ──
select is(pg_temp.set_at('seller') || ' ' || pg_temp.set_at('buyer'), 'false false', 'a link takes nothing over by itself until somebody says so');
select is(pg_temp.buys('old', 'Stool', '3', 4000), 'proposed', 'and what comes in waits for a person');
select is(pg_temp.switch(3, 102, 502, true), 'ERR DKN01', 'whoever may not purchase does not switch it at the buyer');
select is(pg_temp.switch(5, 102, 502, true) || pg_temp.switch(5, 103, 502, true) || pg_temp.switch(1, 101, 502, true), 'ERR DKN01ERR DKQ01ERR DKQ01', 'nobody switches the link of another business');
select is(pg_temp.switch(2, 102, 502, true, true) || pg_temp.switch(1, 101, 501, true, true), 'ERR DKN01ERR DKN01', 'nor does an assistant, on either side');
update public.workspaces set role_permissions = '{"admin": ["issueInvoices"], "member": ["managePurchases"]}' where id = pg_temp.u(102);
insert into public.members (id, workspace_id, status) values (pg_temp.u(302), pg_temp.u(102), 'customer');
insert into public.billing_party_links (id, workspace_id, member_id, target_workspace_id, state, request_id, requested_by, decided_at) values
  (pg_temp.u(503), pg_temp.u(102), pg_temp.u(302), pg_temp.u(103), 'confirmed', pg_temp.u(593), pg_temp.u(202), now()),
  (pg_temp.u(504), pg_temp.u(101), pg_temp.u(301), pg_temp.u(103), 'requested', pg_temp.u(594), pg_temp.u(201), null);
select is(pg_temp.switch(3, 102, 503, true), 'ERR DKN01', 'the right to purchase does not switch it for the orders of a customer');
select is(pg_temp.switch(1, 101, 504, true), 'ERR DKQ22 no_link', 'a link that nobody confirmed takes nothing over');
do $do$ begin perform pg_temp.flag(101, 'interWorkspaceOrders', false); end $do$;
select ok(pg_temp.switch(1, 101, 501, true) like 'ERR %', 'nor is it switched on while the function is off');
do $do$ begin perform pg_temp.flag(101, 'interWorkspaceOrders', true); perform pg_temp.must(pg_temp.switch(6, 101, 501, true)); perform pg_temp.must(pg_temp.switch(3, 102, 502, true)); end $do$;
-- what is taken over is about this file, up to where about 1511: a limit no change here goes beyond
do $do$ begin
  perform pg_temp.must(pg_temp.as_user(1, format('select public.set_counterpart_limit_v1(%L, %L, 100, null, gen_random_uuid())::text', pg_temp.u(101), pg_temp.u(501))));
  perform pg_temp.must(pg_temp.as_user(2, format('select public.set_counterpart_limit_v1(%L, %L, 100, null, gen_random_uuid())::text', pg_temp.u(102), pg_temp.u(502))));
end $do$;
select is(pg_temp.set_at('seller') || ', ' || pg_temp.set_at('buyer'), 'true since Paul SERRE, true since Nora VIDAL', 'each side reads that it is on, since when and by whom');
update public.billing_party_links set auto_accept_since = '2026-01-02' where id = pg_temp.u(501);
select is((pg_temp.must(pg_temp.switch(1, 101, 501, true)) ->> 'auto_accept_since')::date || pg_temp.set_at('seller'), '2026-01-02true since Paul SERRE', 'switched on again it stays with who switched it on first');
select ok(pg_temp.as_user(5, format('select public.billing_party_links_asked_v1(%L)::text', pg_temp.u(103))) || pg_temp.as_user(2, format('select public.billing_party_links_asked_v1(%L)::text', pg_temp.u(102)))
  || pg_temp.as_user(1, format('select public.party_links_asked_v1(%L)::text', pg_temp.u(101))) || (pg_temp.reads(2, 102, 'old')::text) not like '%auto%', 'the other side reads nothing of it');
select throws_ok(format('update public.party_links set auto_accept = true, auto_accept_since = null where id = %L', pg_temp.u(502)), '23514', null, 'on says since when');
select is((pg_temp.row_of('old')).state || ' ' || pg_temp.waits(1, 101), 'proposed 1', 'switching it on answers nothing that waits already');

-- ── what the seller takes over ──
select is(pg_temp.buys('p', 'Oak desk', '4', 9000, pg_temp.u(600)), 'linked', 'a purchase order that comes in is taken over at once');
select is(pg_temp.sold('p'), 'draft: draft Oak desk 4 90', 'as a draft sales order, confirmed by nobody');
select is(pg_temp.who('p') || ' / ' || pg_temp.marked(1, 101, 'p') || ' / ' || pg_temp.marked(2, 102, 'p'), '206 / true none / - none', 'in the name of who switched it on; only the seller reads that it went by itself');
select is(pg_temp.reads(2, 102, 'p') ->> 'state', 'linked', 'the buyer reads that it was accepted');
select is(pg_temp.as_user(2, format('select public.propose_counterpart_v1(%L, ''purchase_order'', %L, %L, 2, %L) ->> ''state''', pg_temp.u(102), (pg_temp.row_of('p')).purchase_order_id, pg_temp.u(101), pg_temp.u(600)))
  || (select count(*) from public.customer_orders where workspace_id = pg_temp.u(101)), 'linked1', 'the same command again answers the same and makes nothing more');
do $do$ begin perform pg_temp.must(pg_temp.confirm('p')); end $do$;
select is(pg_temp.stands('p'), 'in_sync', 'a person confirms it');
select ok(pg_temp.wish('p', jsonb_build_array(pg_temp.want('p', 1, '6')), null, 2, 102, pg_temp.u(601)) not like 'ERR%' and pg_temp.sold('p') = 'confirmed: confirmed Oak desk 4 90 / draft Oak desk 6 90', 'a wish of the buyer becomes an amended draft by itself');
select is(pg_temp.said('p') || ' ' || pg_temp.who('p') || ' / ' || pg_temp.marked(1, 101, 'p') || ' / ' || pg_temp.marked(2, 102, 'p'), 'buyer 1 revise pending 206 206 / true true / - -', 'agreed and marked at the seller, and the buyer reads nothing of how');
select is(pg_temp.bought('p') || ' ' || pg_temp.waits(1, 101), 'sent 2: 1 Oak desk 4 9000 1', 'its purchase order stands until a person confirms; only the older proposal waits');
do $do$ begin perform pg_temp.must(pg_temp.wish('p', jsonb_build_array(pg_temp.want('p', 1, '6')), null, 2, 102, pg_temp.u(601))); end $do$;
select is(pg_temp.said('p'), 'buyer 1 revise pending', 'the same wish sent again says nothing more');
select ok(pg_temp.wish('p', jsonb_build_array(pg_temp.want('p', 1, '7'))) not like 'ERR%' and pg_temp.said('p') = 'buyer 1 revise superseded, buyer 2 revise pending' and pg_temp.sold('p') like '%/ draft Oak desk 6 90' and (pg_temp.change('p', 'buyer')).agreed_at is null,
  'while a draft is open the next wish waits for a person');
do $do$ begin perform pg_temp.must(pg_temp.confirm('p')); end $do$;

-- ── what the buyer takes over ──
select is(pg_temp.stands('p') || ', ' || pg_temp.bought('p'), 'pending_seller, sent 3: 1 Oak desk 6 9000', 'while the newer wish waits, what a person of the seller confirms is written into the purchase order by itself');
select is(pg_temp.said('p') || ' ' || pg_temp.marked(2, 102, 'p'), 'buyer 1 revise superseded, buyer 2 revise pending, seller 1 revise applied - -,true', 'both sides on: it ends there');
select is(pg_temp.sells('q', pg_temp.line(11, 'Lamp', '2', '20')), 'linked', 'a sales order of the seller is taken over at once');
select is(pg_temp.bought('q') || ' ' || pg_temp.who('q') || ' ' || pg_temp.marked(2, 102, 'q') || ' ' || pg_temp.marked(1, 101, 'q'), 'draft 1: 1 Lamp 2 2000 203 true none - none', 'as a draft purchase order that nobody has sent');
select ok(pg_temp.sets('q', 11, '{"unit_price": "25"}') not like 'ERR%' and pg_temp.bought('q') = 'draft 2: 1 Lamp 2 2500' and pg_temp.stands('q') = 'in_sync', 'a new price of the seller is taken over too');

-- ── what waits for a person ──
do $do$ begin perform pg_temp.joined('quote', jsonb_build_array(pg_temp.line(21, 'Shelf', '5', '30')), true); end $do$;
select is((pg_temp.row_of('quote')).automatic, false, 'a quote is accepted by a person');
do $do$ declare q uuid; begin
  q := (pg_temp.must(pg_temp.as_user(1, format('select public.save_customer_quote_draft_v1(%L, null, null, %L, %L, %L, '''', '''', '''', %L)::text', pg_temp.u(101), pg_temp.u(301), pg_temp.today(), pg_temp.today() + 30, jsonb_build_array(pg_temp.line(22, 'Rug', '1', '50'))))) ->> 'quote_id')::uuid;
  perform pg_temp.must(pg_temp.as_user(1, format('select public.send_customer_quote_v1(%L, %L, 1, %s)::text', pg_temp.u(101), q, (select r.draft_version from public.customer_quote_revisions r where r.quote_id = q))));
  insert into t values ('q2', (pg_temp.must(pg_temp.as_user(1, format('select public.propose_counterpart_v1(%L, ''quote'', %L, %L, 1, gen_random_uuid())::text', pg_temp.u(101), q, pg_temp.u(102)))) ->> 'id')::uuid); end $do$;
select is((pg_temp.row_of('q2')).state || ' ' || pg_temp.waits(2, 102), 'proposed 1', 'a quote that comes in waits, for it would place an order');
do $do$ begin perform pg_temp.receive('quote', 1, '2'); end $do$;
select ok(pg_temp.sets('quote', 21, '{"quantity": "1"}') not like 'ERR%' and pg_temp.said('quote') = 'seller 1 revise pending' and pg_temp.stands('quote') = 'pending_buyer', 'less than what arrived waits; the seller''s confirmation stands');
select is(pg_temp.bought('quote'), 'partly_received 3: 1 Shelf 5 3000 2', 'and nothing of it is written');
select ok(pg_temp.answer(2, 102, 'quote', 'seller') like '%received%' and pg_temp.stands('quote') = 'diverged received', 'a person who accepts it learns that it was received');
select ok(pg_temp.seller_cancels('quote') not like 'ERR%' and pg_temp.said('quote') like '%seller 2 cancel pending' and pg_temp.bought('quote') like 'partly_received%', 'a cancellation waits once goods arrived');
do $do$ begin perform pg_temp.joined('bill', jsonb_build_array(pg_temp.line(31, 'Chair', '4', '30'))); perform pg_temp.bill('bill', 701, 'R-1'); end $do$;
select ok(pg_temp.sets('bill', 31, '{"unit_price": "29"}') not like 'ERR%' and pg_temp.said('bill') = 'seller 1 revise pending' and pg_temp.bought('bill') = 'sent 2: 1 Chair 4 3000', 'another price of a billed line waits');
select ok(pg_temp.seller_cancels('bill') not like 'ERR%' and pg_temp.said('bill') = 'seller 1 revise superseded, seller 2 cancel pending' and pg_temp.bought('bill') like 'sent%', 'and so does a cancellation while a bill waits');
do $do$ begin perform pg_temp.joined('close', jsonb_build_array(pg_temp.line(41, 'Vase', '4', '30'))); perform pg_temp.receive('close', 1, '3'); perform pg_temp.must(pg_temp.buyer_does('close', 'close_purchase_order_rest_v1', 'Enough')); end $do$;
select ok(pg_temp.said('close') = 'buyer 1 revise pending' and pg_temp.sold('close') = 'confirmed: confirmed Vase 4 30 / draft Vase 3 30', 'a closed rest of the buyer becomes an amended draft');
select ok(pg_temp.sets('close', 41, '{"quantity": "5"}') not like 'ERR%' and pg_temp.said('close') like '%seller 1 revise pending', 'what a closed purchase order cannot take waits');
do $do$ begin perform pg_temp.sells('usd', pg_temp.line(51, 'Clock', '1', '70')); update public.purchase_orders set currency = 'USD' where id = (pg_temp.row_of('usd')).purchase_order_id; end $do$;
select ok(pg_temp.sets('usd', 51, '{"quantity": "2"}') not like 'ERR%' and pg_temp.said('usd') = 'seller 1 revise pending' and pg_temp.bought('usd') = 'draft 1: 1 Clock 1 7000', 'two currencies: it waits');

-- a line that is billed keeps its rate of VAT
do $do$ begin perform pg_temp.sells('vat', pg_temp.line(52, 'Bench', '4', '70')); update public.purchase_order_lines set vat_rate_percent = 10, vat_rate_id = pg_temp.u(312) where order_id = (pg_temp.row_of('vat')).purchase_order_id;
  perform pg_temp.must(pg_temp.as_user(2, format('select public.mark_purchase_order_sent_v1(%L, %L, 1, gen_random_uuid())::text', pg_temp.u(102), (pg_temp.row_of('vat')).purchase_order_id)));
  perform pg_temp.bill('vat', 702, 'R-2'); perform pg_temp.must(pg_temp.sets('vat', 52, '{"quantity": "6"}')); end $do$;
select is((select concat_ws(' ', trim_scale(l.quantity), trim_scale(l.vat_rate_percent), l.vat_rate_id = pg_temp.u(312)) from public.purchase_order_lines l where l.order_id = (pg_temp.row_of('vat')).purchase_order_id), '6 10 t',
  'more of a billed line is agreed and its rate of VAT stays');
do $do$ begin perform pg_temp.must(pg_temp.sets('vat', 52, '{"unit_price": "71"}')); update public.interworkspace_changes set applying_xact = pg_current_xact_id() where id = (pg_temp.change('vat', 'seller')).id;
  perform set_config('deskilo.interworkspace_change', (pg_temp.change('vat', 'seller')).id::text, true); end $do$;
select throws_ok(format('update public.purchase_order_lines set vat_rate_percent = 20 where order_id = %L', (pg_temp.row_of('vat')).purchase_order_id), 'DKQ19', 'line 1 is billed', 'an agreed change that would move the rate is refused');
do $do$ begin perform set_config('deskilo.interworkspace_change', '', true); end $do$;

-- ── cancellations ──
do $do$ begin perform pg_temp.joined('c1', jsonb_build_array(pg_temp.line(61, 'Tray', '4', '30'))); perform pg_temp.joined('c2', jsonb_build_array(pg_temp.line(62, 'Cup', '4', '30')));
  perform pg_temp.joined('c3', jsonb_build_array(pg_temp.line(63, 'Jug', '4', '30'))); end $do$;
select ok(pg_temp.seller_cancels('c1') not like 'ERR%' and pg_temp.said('c1') = 'seller 1 cancel applied' and pg_temp.bought('c1') like 'cancelled%' and pg_temp.stands('c1') = 'in_sync', 'what the seller cancels before anything arrived is cancelled at the buyer');
select is(pg_temp.who('c1') || ' ' || pg_temp.marked(2, 102, 'c1') || ' ' || pg_temp.marked(1, 101, 'c1'), '202 203 - true - -', 'marked at the buyer alone');
select ok(pg_temp.buyer_does('c2', 'cancel_purchase_order_v1', 'Not needed') not like 'ERR%' and pg_temp.said('c2') = 'buyer 1 cancel applied' and pg_temp.sold('c2') like 'cancelled%' and pg_temp.stands('c2') = 'in_sync', 'what the buyer cancels before anything was delivered is cancelled at the seller');
select is((select right(o.cancelled_by_member_id::text, 3) from public.customer_orders o where o.id = (pg_temp.row_of('c2')).sales_order_id), '206', 'by the member who switched it on');
do $do$ begin insert into public.goods_deliveries (workspace_id, source_kind, source_id, request_id, delivered_by_member_id) values (pg_temp.u(101), 'order', (pg_temp.row_of('c3')).sales_order_id, gen_random_uuid(), pg_temp.u(201)); end $do$;
select ok(pg_temp.buyer_does('c3', 'cancel_purchase_order_v1', 'Not needed') not like 'ERR%' and pg_temp.said('c3') = 'buyer 1 cancel pending' and pg_temp.sold('c3') like 'confirmed%', 'once goods were delivered it waits, and the buyer''s order is cancelled all the same');

-- ── who switched it on ──
do $do$ begin perform pg_temp.joined('w', jsonb_build_array(pg_temp.line(71, 'Box', '4', '10'))); end $do$;
update public.members set status = 'paused' where id = pg_temp.u(203);
select ok(pg_temp.sets('w', 71, '{"unit_price": "11"}') not like 'ERR%' and pg_temp.said('w') = 'seller 1 revise pending' and pg_temp.set_at('buyer') = 'true since Nora VIDAL', 'while the member who switched it on is paused it waits, and stays switched on');
update public.members set status = 'active' where id = pg_temp.u(203);
update public.workspaces set role_permissions = '{"admin": ["issueInvoices"], "member": []}' where id = pg_temp.u(102);
select ok(pg_temp.sets('w', 71, '{"unit_price": "12"}') not like 'ERR%' and pg_temp.said('w') = 'seller 1 revise superseded, seller 2 revise pending', 'nor for one who lost the right to purchase');
update public.workspaces set role_permissions = '{"admin": ["issueInvoices"], "member": ["managePurchases"]}' where id = pg_temp.u(102);
select ok(pg_temp.sets('w', 71, '{"unit_price": "13"}') not like 'ERR%' and pg_temp.said('w') like '%seller 3 revise applied', 'with the right back it is taken over again');
update public.members set status = 'exited' where id = pg_temp.u(203);
select ok(pg_temp.sets('w', 71, '{"unit_price": "14"}') not like 'ERR%' and pg_temp.said('w') like '%seller 4 revise pending' and pg_temp.set_at('buyer') = 'true since Nora VIDAL', 'nor for one who left');
update public.workspaces set role_permissions = '{"admin": [], "member": []}' where id = pg_temp.u(101);
select is(pg_temp.buys('w2', 'Pen', '1', 100), 'proposed', 'at the seller it waits once the right to invoice is gone');
do $do$ begin perform pg_temp.must(pg_temp.switch(1, 101, 501, true)); perform pg_temp.must(pg_temp.switch(2, 102, 502, true)); end $do$;
select is(right(pg_temp.set_at('seller'), 11) = 'Paul SERRE' or pg_temp.set_at('buyer') like '%VIDAL', false, 'another person who may switches it on in their own name');
select is(pg_temp.buys('w3', 'Ink', '1', 100) || ' ' || pg_temp.who('w3'), 'linked 201', 'and from then on it is taken over again');

-- ── functions, the end of a link, off again ──
do $do$ begin perform pg_temp.joined('f', jsonb_build_array(pg_temp.line(81, 'Key', '4', '10'))); perform pg_temp.flag(102, 'purchaseOrders', false); end $do$;
select ok(pg_temp.sets('f', 81, '{"unit_price": "11"}') not like 'ERR%' and pg_temp.said('f') = 'seller 1 revise pending', 'without purchase orders at the buyer it waits');
do $do$ begin perform pg_temp.flag(102, 'purchaseOrders', true); perform pg_temp.flag(101, 'goodsDelivery', true); end $do$;
select is(pg_temp.buys('g', 'Mat', '1', 100), 'linked', 'a seller that delivers goods takes over too, with its own way of handing over');
do $do$ begin perform pg_temp.flag(101, 'salesOrders', false); end $do$;
select ok(pg_temp.buyer_does('g', 'cancel_purchase_order_v1', 'No') not like 'ERR%' and pg_temp.said('g') = 'buyer 1 cancel pending' and pg_temp.sold('g') like 'draft%', 'without sales orders at the seller it waits');
do $do$ begin perform pg_temp.flag(101, 'salesOrders', true); perform pg_temp.flag(102, 'interWorkspaceOrders', false); end $do$;
select ok(pg_temp.sets('f', 81, '{"unit_price": "12"}') not like 'ERR%' and pg_temp.said('f') = 'seller 1 revise pending', 'with the function off at the buyer nothing is said or taken');
select is(pg_temp.must(pg_temp.switch(2, 102, 502, false)) ->> 'auto_accept', 'false', 'it is switched off with the function off');
do $do$ begin perform pg_temp.flag(102, 'interWorkspaceOrders', true); end $do$;
select is(pg_temp.sells('off', pg_temp.line(91, 'Bin', '1', '5')) || ' ' || pg_temp.set_at('buyer'), 'proposed false', 'off again, what comes in waits');
do $do$ begin update public.billing_party_links set state = 'revoked', revoked_at = now() where id = pg_temp.u(501); end $do$;
select is(pg_temp.must(pg_temp.switch(1, 101, 501, false)) ->> 'auto_accept', 'false', 'and it is switched off after the link ended');
select is(pg_temp.switch(1, 101, 501, true), 'ERR DKQ22 no_link', 'but not on');
select is(pg_temp.as_user(5, format('select public.counterparts_v1(%L)::text', pg_temp.u(103))), '[]', 'a third business reads nothing of any of it');
select is((select count(*)::int from information_schema.routine_privileges where routine_schema = 'public' and grantee in ('PUBLIC', 'anon', 'authenticated')
  and (routine_name ~ '^(amend_customer_order|discard_customer_order_draft|cancel_customer_order|save_customer_order_draft|save_purchase_order|cancel_purchase_order|setting_value)_core$' or routine_name in ('interworkspace_take_over', 'interworkspace_accept', 'interworkspace_auto'))), 0, 'what takes over is called by the server alone');
select is(pg_temp.books(), (select before from money), 'no invoice, posting, payable or request came of any of it');

select * from finish();
rollback;
