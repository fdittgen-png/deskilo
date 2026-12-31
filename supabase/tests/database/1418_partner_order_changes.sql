-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Two linked businesses change the order they share: what the seller confirms waits for the buyer, what the buyer wishes waits for
-- the seller, and only what both agreed is written into the purchase order that was sent, never below what was received or billed.
-- Sessions of the seller, the buyer, a person of the buyer without the right to purchase, an assistant and a third business.
-- Rolled back.
begin;
select plan(165);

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

-- ── a price the seller changes ──
do $do$ begin perform pg_temp.joined('a', jsonb_build_array(pg_temp.line(1, 'Oak desk', '4', '100'), pg_temp.line(2, 'Lamp', '2', '20', 'crate'))); end $do$;
select is(pg_temp.stands('a'), 'in_sync', 'an accepted quote and the order made of it are equal');
select is(pg_temp.said('a'), 'nothing', 'and the first confirmation of the same terms says nothing');
select is(pg_temp.waits(2, 102) || pg_temp.waits(1, 101), '00', 'nothing waits');
do $do$ begin perform pg_temp.must(pg_temp.sets('a', 1, '{"unit_price": "90"}')); end $do$;
select is(pg_temp.said('a'), 'seller 1 revise pending', 'a lower price the seller confirms is a change');
select is(pg_temp.stands('a'), 'pending_buyer', 'the buyer is asked');
select is(pg_temp.bought('a'), 'sent 2: 1 Oak desk 4 10000, 2 Lamp · crate 2 2000', 'and its order stands as it was sent');
select is(pg_temp.waits(2, 102) || pg_temp.waits(1, 101) || pg_temp.waits(3, 102), '10none', 'it waits for the buyer, and for nobody who may not purchase');
select is(pg_temp.reads(2, 102, 'a') #>> '{changes,0,terms,lines,0,unit_price_cents}', '9000', 'the buyer reads the terms asked for');
select is(pg_temp.reads(2, 102, 'a') #>> '{changes,0,terms,lines,0,match}', pg_temp.want('a', 1, '1') ->> 'id', 'beside its own line');
select is(concat_ws(' ', pg_temp.reads(2, 102, 'a') #>> '{changes,0,can_answer}', pg_temp.reads(1, 101, 'a') #>> '{changes,0,can_answer}'), 'true false', 'and answers it; the seller does not answer its own');
select is(pg_temp.answer(1, 101, 'a', 'seller'), 'ERR DKQ01', 'nor does the server let it');
select is(pg_temp.answer(3, 102, 'a', 'seller'), 'ERR DKN01', 'nor a person without the right');
select is(pg_temp.answer(2, 102, 'a', 'seller', p_client => true), 'ERR DKN01', 'nor an assistant');
select is(pg_temp.answer(5, 103, 'a', 'seller'), 'ERR DKQ01', 'a third business does not find it');
select is(pg_temp.as_user(5, format('select public.counterparts_v1(%L)::text', pg_temp.u(103))), '[]', 'and reads nothing');
select is(pg_temp.as_user(2, 'select count(*)::text from public.interworkspace_changes'), 'ERR 42501', 'the table itself is not read');
create temp table told as select pg_temp.answer(2, 102, 'a', 'seller', p_request => pg_temp.u(901))::jsonb as j;
select is((select concat_ws(' ', j ->> 'state', j ->> 'sync_state', (j ->> 'document_id')::uuid = (pg_temp.row_of('a')).purchase_order_id) from told), 'applied in_sync t', 'the buyer accepts');
select is(pg_temp.bought('a'), 'sent 3: 1 Oak desk 4 9000, 2 Lamp · crate 2 2000', 'and its sent order has the price, in place, one revision newer');
select is(pg_temp.stands('a'), 'in_sync', 'both are equal');
select is(pg_temp.answer(2, 102, 'a', 'seller', p_number => 1, p_request => pg_temp.u(901))::jsonb, (select j from told), 'the same answer again is the same');
select is(pg_temp.answer(2, 102, 'a', 'seller', p_number => 1)::jsonb ->> 'state', 'applied', 'also as another request');
select is(pg_temp.bought('a') || ' ' || pg_temp.said('a'), 'sent 3: 1 Oak desk 4 9000, 2 Lamp · crate 2 2000 seller 1 revise applied', 'it has one effect and no echo');
select is((select concat_ws(' ', c.terms_before #>> '{lines,0,unit_price_cents}', c.terms_after #>> '{lines,0,unit_price_cents}', c.agreed_by = pg_temp.u(202), c.agreed_at is not null)
  from public.interworkspace_changes c where c.order_id = (select id from t where k = 'a')), '10000 9000 t t', 'the terms before and after are kept, with who agreed and when');

-- ── the door is shut ──
create or replace function pg_temp.pushes(p_k text, p_sql text) returns text language plpgsql as $f$
begin execute replace(p_sql, '?', quote_literal((pg_temp.row_of(p_k)).purchase_order_id)); return 'written'; exception when others then return sqlstate || ' ' || sqlerrm; end $f$;
do $do$ begin perform set_config('deskilo.interworkspace_change', (pg_temp.change('a', 'seller', 1)).id::text, true); end $do$;
select is(pg_temp.pushes('a', 'update public.purchase_order_lines set quantity = 9 where order_id = ?'), 'P0001 the lines of a sent purchase order are frozen', 'after the write the door is shut in the same transaction');
select is(pg_temp.pushes('a', 'update public.purchase_orders set expected_on = ''2030-01-01'' where id = ?'), 'P0001 only a draft purchase order is edited', 'for the day too');
do $do$ begin perform pg_temp.must(pg_temp.sets('a', 1, '{"unit_price": "85"}')); perform set_config('deskilo.interworkspace_change', (pg_temp.change('a', 'seller')).id::text, true); end $do$;
select is(pg_temp.pushes('a', 'update public.purchase_order_lines set quantity = 9 where order_id = ?'), 'P0001 the lines of a sent purchase order are frozen', 'the setting set by hand opens nothing, also while a change waits');
do $do$ begin update public.interworkspace_changes set applying_xact = pg_current_xact_id() where id = (pg_temp.change('a', 'seller')).id; end $do$;
select is(pg_temp.pushes('a', 'update public.purchase_orders set supplier_id = ' || quote_literal(pg_temp.u(404)) || ' where id = ?'), 'P0001 only a draft purchase order is edited', 'open, it moves no supplier');
select is(pg_temp.pushes('a', 'update public.purchase_orders set currency = ''CHF'' where id = ?'), 'P0001 only a draft purchase order is edited', 'no currency');
select is(pg_temp.pushes('a', 'update public.purchase_orders set note = ''x'' where id = ?'), 'P0001 only a draft purchase order is edited', 'no note');
select is(pg_temp.pushes('a', 'update public.purchase_orders set number = 99 where id = ?'), 'P0001 a purchase order keeps its space and its number', 'no number');
select is(pg_temp.pushes('a', 'update public.purchase_order_lines set received_quantity = 1, quantity = 9 where order_id = ?'), 'P0001 the lines of a sent purchase order are frozen', 'nothing of what was received');
do $do$ begin update public.interworkspace_changes set applying_xact = null where id = (pg_temp.change('a', 'seller')).id; perform set_config('deskilo.interworkspace_change', '', true); end $do$;
select is(pg_temp.as_user(2, 'select public.interworkspace_into_purchase_order(null, null, null, null, null)::text'), 'ERR 42501', 'and nobody calls the function that opens it');
select is(pg_temp.as_user(2, format('select public.save_purchase_order_v1(%L, gen_random_uuid(), 3, %L)::text', pg_temp.u(102), jsonb_build_object('order_id', (pg_temp.row_of('a')).purchase_order_id, 'supplier_id', pg_temp.u(401),
  'lines', '[{"description": "x", "quantity": "1", "unit_price_cents": 1}]'::jsonb))), 'ERR DKG32 {"state": "sent", "reason": "not_draft"}', 'a sent order is still not edited by hand');

-- ── refused by the buyer, then taken or sent ──
select is(pg_temp.answer(2, 102, 'a', 'seller', '  '), 'ERR DKQ06 reason', 'refusing needs a reason');
select is(pg_temp.answer(2, 102, 'a', 'seller', 'We agreed on 90')::jsonb ->> 'sync_state', 'diverged', 'a change of the seller that is refused leaves the two different');
select is(pg_temp.stands('a') || ' ' || pg_temp.bought('a'), 'diverged terms sent 3: 1 Oak desk 4 9000, 2 Lamp · crate 2 2000', 'both read it, and nothing is written');
select is(pg_temp.reads(1, 101, 'a') #>> '{answered,0,reason}', 'We agreed on 90', 'the seller reads why');
select is(pg_temp.answer(2, 102, 'a', 'seller', p_number => 2), 'ERR DKQ20 answered', 'what was refused is not accepted after all');
select is(pg_temp.as_user(2, format('select public.take_counterpart_v1(%L, %L, ''old'', gen_random_uuid())::text', pg_temp.u(102), (select id from t where k = 'a'))), 'ERR DKQ20 stale', 'their terms are taken only as they were read');
select is(pg_temp.settles(2, 102, 'a', true, pg_temp.u(902))::jsonb ->> 'sync_state', 'in_sync', 'the buyer takes the seller''s terms');
select is(pg_temp.settles(2, 102, 'a', true, pg_temp.u(902))::jsonb ->> 'state', 'applied', 'once, however often it is sent');
select is(pg_temp.bought('a'), 'sent 4: 1 Oak desk 4 8500, 2 Lamp · crate 2 2000', 'and has them');
select is(pg_temp.settles(2, 102, 'a', false), 'ERR DKQ20 stale', 'where nothing differs nothing is sent');

-- ── a wish of the buyer ──
do $do$ begin perform pg_temp.joined('b', jsonb_build_array(pg_temp.line(11, 'Chair', '5', '80'), pg_temp.line(12, 'Rack', '1', '30'))); end $do$;
select is(pg_temp.wish('b', '[]'), 'ERR DKQ06 lines', 'a wish has lines');
select is(pg_temp.wish('b', jsonb_build_array(pg_temp.want('b', 1, '0'))), 'ERR DKQ06 line_1_quantity', 'and quantities');
select is(pg_temp.wish('b', '[{"quantity": "1"}]'), 'ERR DKQ06 line_1_description', 'a new line says what it is');
select is(pg_temp.wish('b', jsonb_build_array(pg_temp.want('a', 1, '1'))), 'ERR DKQ06 line_1_id', 'and a line of another order is none of this one');
select is(pg_temp.wish('b', jsonb_build_array(pg_temp.want('b', 1, '3')), n => 3), 'ERR DKN01', 'a person without the right wishes nothing');
select is(pg_temp.wish('b', jsonb_build_array(pg_temp.want('b', 1, '3')), p_client => true), 'ERR DKN01', 'nor does an assistant');
select is(pg_temp.wish('b', jsonb_build_array(pg_temp.want('b', 1, '3')), n => 1, p_ws => 101), 'ERR DKQ01', 'nor the seller, whose terms are its own order');
select is(pg_temp.wish('b', jsonb_build_array(pg_temp.want('b', 1, '3'), pg_temp.want('b', 2, '1')), p_request => pg_temp.u(903))::jsonb ->> 'sync_state', 'pending_seller', 'the buyer wishes three chairs');
select is(pg_temp.wish('b', jsonb_build_array(pg_temp.want('b', 1, '3'), pg_temp.want('b', 2, '1')), p_request => pg_temp.u(903))::jsonb ->> 'number', '1', 'sent twice it is one wish');
select is(pg_temp.bought('b') || ' / ' || pg_temp.sold('b'), 'sent 2: 1 Chair 5 8000, 2 Rack 1 3000 / confirmed: confirmed Chair 5 80, Rack 1 30', 'neither document moves');
select is(pg_temp.waits(1, 101) || pg_temp.waits(2, 102), '10', 'it waits for the seller');
select is(pg_temp.answer(1, 101, 'b', 'buyer', 'All are made')::jsonb ->> 'sync_state', 'in_sync', 'a wish that is refused leaves the two equal');
do $do$ begin perform pg_temp.wish('b', jsonb_build_array(pg_temp.want('b', 1, '3'), pg_temp.want('b', 2, '1'))); perform pg_temp.wish('b', jsonb_build_array(pg_temp.want('b', 1, '4'), pg_temp.want('b', 2, '1')), 9); end $do$;
select is(pg_temp.said('b'), 'buyer 1 revise refused, buyer 2 revise superseded, buyer 3 revise pending', 'a newer wish takes the place of the older');
select is(pg_temp.answer(1, 101, 'b', 'buyer', p_number => 2), 'ERR DKQ20 stale', 'and the older is not answered any more');
select is(pg_temp.answer(1, 101, 'b', 'buyer', p_request => pg_temp.u(904))::jsonb ->> 'state', 'pending', 'the seller accepts: the wish waits on');
select is(pg_temp.sold('b'), 'confirmed: confirmed Chair 5 80, Rack 1 30 / draft Chair 4 80, Rack 1 30', 'its order has a draft with it, not confirmed');
select is((select r.requested_on - pg_temp.today() from public.customer_order_revisions r where r.order_id = (pg_temp.row_of('b')).sales_order_id and r.status = 'draft'), 9, 'with the day');
select is(pg_temp.stands('b') || ' ' || pg_temp.waits(1, 101), 'pending_seller 0', 'the seller still has to confirm, and is asked nothing more');
select is(pg_temp.answer(1, 101, 'b', 'buyer')::jsonb ->> 'state', 'pending', 'accepted twice it makes one draft');
select ok(pg_temp.confirm('b') not like 'ERR%', 'the seller confirms it');
select is(pg_temp.bought('b') || ' ' || pg_temp.stands('b'), 'sent 3 9: 1 Chair 4 8000, 2 Rack 1 3000 in_sync', 'both have agreed: the purchase order has it at once');
select is(pg_temp.said('b'), 'buyer 1 revise refused, buyer 2 revise superseded, buyer 3 revise applied', 'and no change of the seller comes of it');

-- the seller confirms other terms than the wish
do $do$ begin perform pg_temp.must(pg_temp.wish('b', jsonb_build_array(pg_temp.want('b', 1, '2'), pg_temp.want('b', 2, '1')), 9)); perform pg_temp.must(pg_temp.answer(1, 101, 'b', 'buyer')); perform pg_temp.must(pg_temp.sets('b', 11, '{"unit_price": "95"}')); end $do$;
select ok(pg_temp.said('b') like '%buyer 4 revise superseded, seller 1 revise pending', 'a price that moved with the quantity: the wish is replaced by the seller''s terms');
select is(pg_temp.bought('b'), 'sent 3 9: 1 Chair 4 8000, 2 Rack 1 3000', 'the purchase order waits for the buyer');
do $do$ begin perform pg_temp.must(pg_temp.answer(2, 102, 'b', 'seller')); end $do$;
select is(pg_temp.bought('b') || ' ' || pg_temp.stands('b'), 'sent 4 9: 1 Chair 2 9500, 2 Rack 1 3000 in_sync', 'which then has both');
-- a new line and one left out
do $do$ begin perform pg_temp.must(pg_temp.wish('b', jsonb_build_array(pg_temp.want('b', 1, '2'), '{"description": "Mat", "quantity": "3", "unit": "piece"}'::jsonb), 9)); perform pg_temp.must(pg_temp.answer(1, 101, 'b', 'buyer')); end $do$;
select ok(pg_temp.sold('b') like '%draft Chair 2 95, Mat 3 -', 'a new line has no price until the seller says one');
select ok((with d as (select r.* from public.customer_order_revisions r where r.order_id = (pg_temp.row_of('b')).sales_order_id and r.status = 'draft')
  select pg_temp.as_user(1, format('select public.save_customer_order_draft_v1(%L, %L, %s, %L, %L, %L, '''', '''', %L)::text', pg_temp.u(101), d.order_id, d.draft_version, pg_temp.u(301), d.ordered_on, d.requested_on,
    (select jsonb_agg(case when e ->> 'description' = 'Mat' then e || '{"unit_price": "15", "vat_rate_id": null}' else e end order by i) from jsonb_array_elements(d.lines) with ordinality x(e, i)))) from d) not like 'ERR%', 'the seller prices it');
do $do$ begin perform pg_temp.must(pg_temp.confirm('b')); perform pg_temp.must(pg_temp.answer(2, 102, 'b', 'seller')); end $do$;
select is(pg_temp.bought('b') || ' ' || pg_temp.stands('b'), 'sent 5 9: 1 Chair 2 9500, 3 Mat 3 1500 in_sync', 'agreed, the line is added with a number of its own and the other is gone');

-- ── both at once ──
do $do$ begin perform pg_temp.joined('c', jsonb_build_array(pg_temp.line(21, 'Table', '2', '200'))); perform pg_temp.must(pg_temp.sets('c', 21, '{"unit_price": "210"}'));
  perform pg_temp.must(pg_temp.wish('c', jsonb_build_array(pg_temp.want('c', 1, '3')))); end $do$;
select is((select string_agg(e ->> 'side', ' ') from jsonb_array_elements(pg_temp.reads(2, 102, 'c') -> 'changes') e), 'seller buyer', 'the seller changes a price while the buyer wishes a quantity: both are shown');
savepoint dated;
set constraints all immediate;
alter table public.interworkspace_changes disable trigger user; alter table public.workspace_clocks disable trigger user;
update public.interworkspace_changes set created_datetime = made_at, modified_datetime = made_at, made_at = made_at + case side when 'seller' then interval '5 years' else interval '0' end where order_id = (select id from t where k = 'c');
insert into public.workspace_clocks (workspace_id, company_id, chosen_at, stands_at) values (pg_temp.u(101), pg_temp.u(101), now() + interval '5 years', now() + interval '5 years');
select set_config('deskilo.clock', '', true);
select is((select string_agg(e ->> 'side', ' ') from jsonb_array_elements(pg_temp.reads(2, 102, 'c') -> 'changes') e) || ' ' || (public.interworkspace_sync(pg_temp.row_of('c'))).state,
  'seller buyer pending_buyer', 'a seller on a date years ahead made its change first all the same, and that one is answered first');
rollback to savepoint dated;
do $do$ begin perform pg_temp.must(pg_temp.sets('c', 21, '{"unit_price": "220"}')); end $do$;
select is(pg_temp.answer(2, 102, 'c', 'seller', p_number => 1), 'ERR DKQ20 stale', 'an acceptance of the older price is refused');
select is(pg_temp.bought('c'), 'sent 2: 1 Table 2 20000', 'and writes nothing');
do $do$ begin perform pg_temp.must(pg_temp.answer(2, 102, 'c', 'seller')); end $do$;
select is(pg_temp.bought('c') || ' ' || pg_temp.stands('c'), 'sent 3: 1 Table 2 22000 pending_seller', 'the current one is written, and the wish still waits');
do $do$ begin perform pg_temp.must(pg_temp.answer(1, 101, 'c', 'buyer')); perform pg_temp.must(pg_temp.confirm('c')); end $do$;
select is(pg_temp.bought('c') || ' ' || pg_temp.stands('c'), 'sent 4: 1 Table 3 22000 in_sync', 'a wish names no price: confirmed, it comes at the price agreed meanwhile');
select ok(pg_temp.said('c') like '%buyer 1 revise applied%', 'in one round');

-- ── what was received and what is billed ──
do $do$ begin perform pg_temp.joined('d', jsonb_build_array(pg_temp.line(31, 'Shelf', '5', '50'), pg_temp.line(32, 'Hook', '9', '1'))); end $do$;
select is(pg_temp.receive('d', 1, '3'), 'partly_received', 'three of five shelves arrive');
select is(pg_temp.wish('d', jsonb_build_array(pg_temp.want('d', 1, '2'), pg_temp.want('d', 2, '9'))), 'ERR DKQ19 line_1_received', 'the buyer cannot wish for fewer than arrived');
select is(pg_temp.wish('d', jsonb_build_array(pg_temp.want('d', 2, '9'))), 'ERR DKQ19 line_1_received', 'nor for none');
do $do$ begin perform pg_temp.must(pg_temp.sets('d', 31, '{"quantity": "2"}')); end $do$;
select is(pg_temp.answer(2, 102, 'd', 'seller')::jsonb - 'id' - 'change_id' - 'document_id', '{"side": "seller", "number": 1, "kind": "revise", "state": "refused", "refusal": "received", "sync_state": "diverged", "sync_reason": "received", "sync_detail": {"line": 1}}',
  'fewer than arrived is not written when it is accepted either, and says why');
select is(pg_temp.bought('d') || ' ' || pg_temp.stands('d'), 'partly_received 3: 1 Shelf 5 5000 3, 2 Hook 9 100 diverged received', 'the order stays as it is and both read the reason');
select ok(not (pg_temp.reads(1, 101, 'd') ? 'sync_detail') and pg_temp.reads(2, 102, 'd') ? 'sync_detail', 'the line is the buyer''s to read');
do $do$ begin perform pg_temp.must(pg_temp.sets('d', 31, '{"description": "Board"}')); end $do$;
select is(pg_temp.answer(2, 102, 'd', 'seller')::jsonb ->> 'refusal', 'received', 'another thing on a line that arrived is refused too');
do $do$ begin perform pg_temp.must(pg_temp.sets('d', 31, '{"description": "Shelf", "quantity": "7"}')); perform pg_temp.must(pg_temp.answer(2, 102, 'd', 'seller')); end $do$;
select is(pg_temp.bought('d'), 'partly_received 4: 1 Shelf 7 5000 3, 2 Hook 9 100', 'a raised quantity leaves it partly received');
do $do$ begin perform pg_temp.must(pg_temp.sets('d', 32, null)); perform pg_temp.must(pg_temp.answer(2, 102, 'd', 'seller')); perform pg_temp.must(pg_temp.sets('d', 31, '{"quantity": "3"}')); perform pg_temp.must(pg_temp.answer(2, 102, 'd', 'seller')); end $do$;
select is(pg_temp.bought('d') || ' ' || pg_temp.stands('d'), 'received 6: 1 Shelf 3 5000 3 in_sync', 'lowered to what arrived, the order is received by the usual way');
do $do$ begin perform pg_temp.must(pg_temp.sets('d', 31, '{"unit_price": "60"}')); end $do$;
select is(pg_temp.answer(2, 102, 'd', 'seller')::jsonb ->> 'refusal', 'received', 'an order that is complete takes no change');
select is(pg_temp.receive('d', 1, '1'), 'ERR DKG32 {"state": "received", "reason": "not_sent"}', 'nor another delivery');

do $do$ begin perform pg_temp.joined('e', jsonb_build_array(pg_temp.line(41, 'Paper', '10', '4'), pg_temp.line(42, 'Ink', '2', '9'))); perform pg_temp.bill('e', 941, 'F-77'); perform pg_temp.must(pg_temp.sets('e', 41, '{"unit_price": "5"}')); end $do$;
select is(pg_temp.answer(2, 102, 'e', 'seller')::jsonb ->> 'refusal', 'billed', 'a price on a billed line is kept, while the bill waits');
select is(concat_ws(' ', pg_temp.stands('e'), pg_temp.reads(2, 102, 'e') -> 'sync_detail'), 'diverged billed {"bill": "F-77", "line": 1}', 'the buyer reads which bill it is');
select ok(pg_temp.reads(1, 101, 'e')::text not like '%F-77%', 'the seller does not');
select is(pg_temp.wish('e', jsonb_build_array(pg_temp.want('e', 1, '9'), pg_temp.want('e', 2, '2'))), 'ERR DKQ19 line_1_billed:F-77', 'nor does its quantity go down; the refusal names the bill');
do $do$ begin perform pg_temp.must(pg_temp.sets('e', 41, '{"unit_price": "4", "quantity": "12"}')); perform pg_temp.must(pg_temp.answer(2, 102, 'e', 'seller')); end $do$;
select is(pg_temp.bought('e'), 'sent 3: 1 Paper 12 400, 2 Ink 2 900', 'a quantity may go up');
do $do$ begin perform pg_temp.must(pg_temp.wish('e', jsonb_build_array(pg_temp.want('e', 1, '12'), pg_temp.want('e', 2, '2'), '{"description": "Clips", "quantity": "1", "unit": "piece"}'::jsonb))); perform pg_temp.must(pg_temp.answer(1, 101, 'e', 'buyer'));
  perform pg_temp.must(pg_temp.as_user(1, format('select public.save_customer_order_draft_v1(%L, %L, %s, %L, %L, null, '''', '''', %L)::text', pg_temp.u(101), r.order_id, r.draft_version, pg_temp.u(301), r.ordered_on,
    (select jsonb_agg(case when x ->> 'description' = 'Clips' then x || '{"unit_price": "3"}' else x end) from jsonb_array_elements(r.lines) x)))) from public.customer_order_revisions r where r.order_id = (pg_temp.row_of('e')).sales_order_id and r.status = 'draft';
  perform pg_temp.must(pg_temp.confirm('e')); perform pg_temp.must(pg_temp.answer(2, 102, 'e', 'seller')); end $do$;
select is(pg_temp.bought('e'), 'sent 4: 1 Paper 12 400, 2 Ink 2 900, 3 Clips 1 300', 'and a line may be added');
select is((select string_agg(coalesce(public.purchase_order_line_bill((pg_temp.row_of('e')).purchase_order_id, n), '-'), ' ' order by n) from generate_series(1, 3) n), 'F-77 F-77 -', 'which that bill does not charge');
do $do$ begin update public.purchase_documents set state = 'approved', decided_by_member_id = pg_temp.u(202) where id = pg_temp.u(941); end $do$;
select is((select public.purchase_order_line_bill((pg_temp.row_of('e')).purchase_order_id, 1)), 'F-77', 'approved it charges the same lines');
do $do$ begin perform pg_temp.joined('f', jsonb_build_array(pg_temp.line(43, 'Tape', '10', '4'))); perform pg_temp.bill('f', 942, 'F-78'); update public.purchase_documents set state = 'rejected' where id = pg_temp.u(942);
  perform pg_temp.bill('f', 943, 'F-79'); update public.purchase_documents set state = 'cancelled' where id = pg_temp.u(943); perform pg_temp.must(pg_temp.sets('f', 43, '{"unit_price": "5", "quantity": "8"}')); end $do$;
select is(pg_temp.answer(2, 102, 'f', 'seller')::jsonb ->> 'state', 'applied', 'a bill that was refused or cancelled locks nothing');
-- a bill of before the lines were counted
do $do$ begin perform pg_temp.joined('g', jsonb_build_array(pg_temp.line(44, 'Glue', '3', '4'))); perform pg_temp.bill('g', 944, 'F-80'); alter table public.purchase_documents disable trigger purchase_documents_guard;
  update public.purchase_documents set order_lines_to = null where id = pg_temp.u(944); alter table public.purchase_documents enable trigger purchase_documents_guard; perform pg_temp.must(pg_temp.sets('g', 44, '{"unit_price": "5"}')); end $do$;
select is(pg_temp.answer(2, 102, 'g', 'seller')::jsonb ->> 'refusal', 'billed', 'a bill handed in before the lines were counted charges all of them');
-- the seller confirms what the buyer's order can no longer take
do $do$ begin perform pg_temp.joined('h', jsonb_build_array(pg_temp.line(45, 'Bench', '6', '40'))); perform pg_temp.must(pg_temp.wish('h', jsonb_build_array(pg_temp.want('h', 1, '4')))); perform pg_temp.must(pg_temp.answer(1, 101, 'h', 'buyer'));
  perform pg_temp.receive('h', 1, '5'); end $do$;
select ok(pg_temp.confirm('h') not like 'ERR%', 'goods that arrived meanwhile do not stop the seller''s confirmation');
select is(pg_temp.sold('h') || ' / ' || pg_temp.bought('h') || ' / ' || pg_temp.stands('h') || ' / ' || pg_temp.said('h'),
  'confirmed: confirmed Bench 4 40 / partly_received 3: 1 Bench 6 4000 5 / diverged received / buyer 1 revise refused received', 'its order is confirmed, the purchase order untouched, and both read why they differ');

-- what the bill is held against does not move with an agreed change
do $do$ begin perform pg_temp.joined('u', jsonb_build_array(pg_temp.line(46, 'Beam', '4', '100'))); perform pg_temp.receive('u', 1, '2'); perform pg_temp.bill('u', 945, 'F-81'); end $do$;
create temp table held as select v.expected_cents as cents from public.purchase_variance(pg_temp.u(945)) v;
do $do$ begin perform pg_temp.must(pg_temp.sets('u', 46, '{"quantity": "6"}')); perform pg_temp.must(pg_temp.answer(2, 102, 'u', 'seller')); perform pg_temp.must(pg_temp.sets('u', 46, '{"unit_price": "70"}')); perform pg_temp.must(pg_temp.answer(2, 102, 'u', 'seller')); end $do$;
select is(pg_temp.bought('u') || ' ' || (select h.cents || ' ' || v.expected_cents from held h, public.purchase_variance(pg_temp.u(945)) v), 'partly_received 4: 1 Beam 6 10000 2 20000 20000',
  'a quantity raised and a price refused beside a bill leave what the bill is compared with');
-- an e-mail of the order on its way
do $do$ begin perform pg_temp.joined('w', jsonb_build_array(pg_temp.line(47, 'Rail', '2', '10'))); perform pg_temp.must(pg_temp.sets('w', 47, '{"unit_price": "12"}'));
  insert into public.purchase_order_sends (id, workspace_id, order_id, state, recipient, actor_member_id) values (pg_temp.u(951), pg_temp.u(102), (pg_temp.row_of('w')).purchase_order_id, 'pending', 'a@b.test', pg_temp.u(202)); end $do$;
select is(pg_temp.answer(2, 102, 'w', 'seller') || ' ' || pg_temp.said('w'), 'ERR 55000 seller 1 revise pending', 'while an e-mail of the order may be on its way the change waits');
do $do$ begin perform pg_temp.must(pg_temp.wish('w', jsonb_build_array(pg_temp.want('w', 1, '3')))); perform pg_temp.must(pg_temp.sets('w', 47, '{"unit_price": "10", "quantity": "3"}')); end $do$;
select is(pg_temp.stands('w') || ' ' || pg_temp.bought('w'), 'diverged sending sent 2: 1 Rail 2 1000', 'and a confirmation of the seller goes through beside it');
do $do$ begin update public.purchase_order_sends set state = 'refused' where id = pg_temp.u(951); perform pg_temp.must(pg_temp.settles(2, 102, 'w', true)); end $do$;
select is(pg_temp.stands('w') || ' ' || pg_temp.bought('w'), 'in_sync sent 3: 1 Rail 3 1000', 'then the buyer takes the terms');
-- an order of the buyer that is joined to nothing
insert into t select 'alone', (pg_temp.must(pg_temp.as_user(2, format('select public.save_purchase_order_v1(%L, gen_random_uuid(), 0, %L)::text', pg_temp.u(102), jsonb_build_object('supplier_id', pg_temp.u(401), 'currency', 'EUR',
  'lines', '[{"description": "Paper", "quantity": "3", "unit": "piece", "unit_price_cents": 1250}]'::jsonb)))) ->> 'id')::uuid;
do $do$ begin perform pg_temp.must(pg_temp.as_user(2, format('select public.mark_purchase_order_sent_v1(%L, %L, 1, gen_random_uuid())::text', pg_temp.u(102), (select id from t where k = 'alone'))));
  perform pg_temp.must(pg_temp.sets('u', 46, '{"unit_price": "100"}')); perform pg_temp.must(pg_temp.sets('u', 46, '{"quantity": "7"}'));
  update public.interworkspace_changes set applying_xact = pg_current_xact_id() where id = (pg_temp.change('u', 'seller')).id; perform set_config('deskilo.interworkspace_change', (pg_temp.change('u', 'seller')).id::text, true); end $do$;
create or replace function pg_temp.pushes_alone() returns text language plpgsql as $f$
begin update public.purchase_order_lines set quantity = 9 where order_id = (select id from t where k = 'alone'); return 'written'; exception when others then return sqlstate; end $f$;
select is(pg_temp.pushes_alone(), 'P0001', 'a change opens the order it belongs to and no other');
do $do$ begin update public.interworkspace_changes set applying_xact = null where id = (pg_temp.change('u', 'seller')).id; perform set_config('deskilo.interworkspace_change', '', true); end $do$;
-- what leaves for the other side
select ok(not exists (select 1 from unnest(array[pg_temp.u(202), pg_temp.u(401), pg_temp.u(941), (pg_temp.row_of('e')).purchase_order_id]) x where pg_temp.reads(1, 101, 'e')::text like '%' || x || '%'),
  'the seller reads terms: no id of the purchase order, of the bill, of the supplier or of a person');
select ok(not exists (select 1 from unnest(array[pg_temp.u(201), pg_temp.u(301), (pg_temp.row_of('e')).sales_order_id]) x where pg_temp.reads(2, 102, 'e')::text like '%' || x || '%'),
  'nor does the buyer read one of the seller''s');

-- ── cancelling ──
do $do$ begin perform pg_temp.joined('i', jsonb_build_array(pg_temp.line(51, 'Lamp', '1', '20'))); perform pg_temp.must(pg_temp.seller_cancels('i')); end $do$;
select is(pg_temp.said('i') || ' ' || pg_temp.stands('i'), 'seller 1 cancel pending pending_buyer', 'the seller cancels: the buyer is asked');
select is(pg_temp.reads(2, 102, 'i') #>> '{changes,0,reason}', 'No oak left', 'with what the seller said about it');
select is(pg_temp.answer(2, 102, 'i', 'seller')::jsonb ->> 'sync_state', 'in_sync', 'it accepts');
select ok(pg_temp.bought('i') like 'cancelled%' and pg_temp.said('i') = 'seller 1 cancel applied', 'its order is cancelled by its own command, with no echo');
-- the seller sets a quote aside that the buyer accepted, without an order of its own
do $do$ begin perform pg_temp.joined('aside', jsonb_build_array(pg_temp.line(58, 'Lamp', '1', '20')), false, false); end $do$;
create or replace function pg_temp.aside() returns text language sql as $f$
  select pg_temp.as_user(1, format('select public.set_aside_customer_quote_v1(%L, %L, %L)::text', pg_temp.u(101), (pg_temp.row_of('aside')).quote_id, 'It came to nothing'))
$f$;
select is((select p.state from public.purchase_orders p where p.id = (pg_temp.row_of('aside')).purchase_order_id), 'sent', 'the buyer accepted a quote and holds its order');
select alike(pg_temp.aside(), 'ERR DKQ26%"partner_order"}%', 'while that order stands the seller does not set the quote aside, and reads no number of it');
do $do$ begin perform pg_temp.must(pg_temp.buyer_does('aside', 'cancel_purchase_order_v1', 'Not needed')); end $do$;
select is(pg_temp.aside()::jsonb ->> 'status', 'cancelled', 'after the buyer cancelled it the seller sets the quote aside');
select is((select p.state from public.purchase_orders p where p.id = (pg_temp.row_of('aside')).purchase_order_id), 'cancelled', 'and the buyer''s order stays cancelled');
do $do$ begin perform pg_temp.joined('j', jsonb_build_array(pg_temp.line(52, 'Lamp', '1', '20'))); perform pg_temp.must(pg_temp.buyer_does('j', 'cancel_purchase_order_v1', 'Not needed')); end $do$;
select is(pg_temp.said('j') || ' ' || pg_temp.stands('j'), 'buyer 1 cancel pending pending_seller', 'the buyer cancels: the seller is asked');
select is(pg_temp.answer(1, 101, 'j', 'buyer')::jsonb ->> 'sync_state' || ' ' || pg_temp.sold('j') || ' ' || pg_temp.said('j'), 'in_sync cancelled: confirmed Lamp 1 20 buyer 1 cancel applied', 'and its order is cancelled too');
do $do$ begin perform pg_temp.joined('l', jsonb_build_array(pg_temp.line(53, 'Lamp', '2', '20'))); perform pg_temp.must(pg_temp.buyer_does('l', 'cancel_purchase_order_v1', 'Not needed'));
  insert into public.goods_deliveries (workspace_id, source_kind, source_id, request_id, delivered_by_member_id) values (pg_temp.u(101), 'order', (pg_temp.row_of('l')).sales_order_id, gen_random_uuid(), pg_temp.u(201)); end $do$;
select is(pg_temp.answer(1, 101, 'l', 'buyer')::jsonb ->> 'refusal', 'delivered', 'after goods left the seller''s order is not cancelled');
select is(pg_temp.sold('l') || ' / ' || pg_temp.stands('l'), 'confirmed: confirmed Lamp 2 20 / diverged delivered', 'it stays, and both read why');
-- a cancellation beside an acceptance
do $do$ begin perform pg_temp.joined('m', jsonb_build_array(pg_temp.line(54, 'Lamp', '2', '20'))); perform pg_temp.must(pg_temp.sets('m', 54, '{"unit_price": "25"}')); perform pg_temp.must(pg_temp.buyer_does('m', 'cancel_purchase_order_v1', 'Too dear')); end $do$;
select is(pg_temp.said('m'), 'seller 1 revise refused cancelled, buyer 1 cancel pending', 'a cancellation answers the price that waited');
select is(pg_temp.answer(2, 102, 'm', 'seller', p_number => 1), 'ERR DKQ20 answered', 'which is not accepted after it');
do $do$ begin perform pg_temp.must(pg_temp.seller_cancels('m')); end $do$;
select is(pg_temp.said('m') || ' ' || pg_temp.stands('m'), 'seller 1 revise refused cancelled, buyer 1 cancel applied in_sync', 'both cancelled on their own: equal, and nothing waits');
-- before the seller made its order
do $do$ begin perform pg_temp.joined('n', jsonb_build_array(pg_temp.line(55, 'Lamp', '2', '20')), p_order => false); perform pg_temp.must(pg_temp.wish('n', jsonb_build_array(pg_temp.want('n', 1, '1')))); end $do$;
select is(pg_temp.answer(1, 101, 'n', 'buyer'), 'ERR DKQ20 no_order', 'a wish waits until the seller has made its order');
do $do$ begin perform pg_temp.must(pg_temp.as_user(1, format('select public.create_order_from_quote_v1(%L, %L)::text', pg_temp.u(101), (pg_temp.row_of('n')).quote_id))); end $do$;
select is(pg_temp.answer(1, 101, 'n', 'buyer'), 'ERR DKQ20 draft_open', 'and while a draft of its own is open');
do $do$ begin perform pg_temp.must(pg_temp.sets('n', 55, '{"quantity": "1"}')); end $do$;
select is(pg_temp.bought('n') || ' ' || pg_temp.stands('n'), 'sent 3: 1 Lamp 1 2000 in_sync', 'the seller that confirms just what was wished has agreed to it');
do $do$ begin perform pg_temp.joined('o', jsonb_build_array(pg_temp.line(56, 'Lamp', '2', '20')), p_confirm => false); perform pg_temp.must(pg_temp.buyer_does('o', 'cancel_purchase_order_v1', 'Not needed')); perform pg_temp.must(pg_temp.answer(1, 101, 'o', 'buyer')); end $do$;
select is(concat_ws(' ', (pg_temp.row_of('o')).sales_order_id is null, pg_temp.stands('o')), 't in_sync', 'a draft of the seller goes with the order the buyer cancelled');

-- ── closing the rest ──
do $do$ begin perform pg_temp.joined('p', jsonb_build_array(pg_temp.line(61, 'Stool', '5', '10'))); perform pg_temp.receive('p', 1, '3'); perform pg_temp.must(pg_temp.buyer_does('p', 'close_purchase_order_rest_v1', 'Three will do')); end $do$;
select is(pg_temp.said('p') || ' ' || (pg_temp.reads(1, 101, 'p') #>> '{changes,0,terms,lines,0,quantity}'), 'buyer 1 revise pending 3', 'the buyer closes the rest: the seller is asked for what was kept');
do $do$ begin perform pg_temp.must(pg_temp.answer(1, 101, 'p', 'buyer')); perform pg_temp.must(pg_temp.confirm('p')); end $do$;
select is(pg_temp.said('p') || ' ' || pg_temp.stands('p'), 'buyer 1 revise applied in_sync', 'confirmed, both are equal, and the closed order was not written');

-- ── a purchase order the seller received, and the day ──
insert into t select 'q', (pg_temp.must(pg_temp.as_user(2, format('select public.propose_counterpart_v1(%L, ''purchase_order'', %L, %L, 2, gen_random_uuid())::text', pg_temp.u(102), x.id, pg_temp.u(101)))) ->> 'id')::uuid
  from (select (pg_temp.must(pg_temp.as_user(2, format('select public.save_purchase_order_v1(%L, gen_random_uuid(), 0, %L)::text', pg_temp.u(102), jsonb_build_object('supplier_id', pg_temp.u(401), 'currency', 'EUR', 'expected_on', pg_temp.today() + 5,
    'lines', '[{"description": "Paper", "quantity": "3", "unit": "piece", "unit_price_cents": 1250}]'::jsonb)))) ->> 'id')::uuid as id) x
 cross join lateral (select pg_temp.as_user(2, format('select public.mark_purchase_order_sent_v1(%L, %L, 1, gen_random_uuid())::text', pg_temp.u(102), x.id)) as sent) y where y.sent not like 'ERR%';
do $do$ begin perform pg_temp.must(pg_temp.as_user(1, format('select public.accept_counterpart_v1(%L, %L, 1, gen_random_uuid())::text', pg_temp.u(101), (select id from t where k = 'q')))); end $do$;
select is(pg_temp.stands('q') || ' ' || (pg_temp.reads(2, 102, 'q') #>> '{theirs,state}') || ' ' || coalesce(pg_temp.reads(2, 102, 'q') #>> '{theirs,terms}', 'unread'), 'in_sync draft unread', 'a draft of the seller is not shown to the buyer');
do $do$ begin update public.customer_order_revisions r set lines = jsonb_set(r.lines, '{0,vat_rate_id}', to_jsonb(pg_temp.u(311))) where r.order_id = (pg_temp.row_of('q')).sales_order_id;
  perform pg_temp.must(pg_temp.confirm('q')); end $do$;
select is(pg_temp.stands('q') || ' ' || pg_temp.said('q'), 'in_sync nothing', 'confirmed as it was ordered it says nothing');
do $do$ begin perform pg_temp.must(pg_temp.wish('q', jsonb_build_array(pg_temp.want('q', 1, '3')), 8)); perform pg_temp.must(pg_temp.answer(1, 101, 'q', 'buyer')); perform pg_temp.must(pg_temp.confirm('q')); end $do$;
select is(pg_temp.bought('q') || ' ' || pg_temp.stands('q'), 'sent 3 8: 1 Paper 3 1250 in_sync', 'the day alone may change');
do $do$ begin perform pg_temp.must(pg_temp.wish('q', jsonb_build_array(pg_temp.want('q', 1, '4')), 8)); perform pg_temp.must(pg_temp.wish('q', jsonb_build_array(pg_temp.want('q', 1, '3')), 8)); end $do$;
select is(pg_temp.stands('q') || ' ' || pg_temp.said('q'), 'in_sync buyer 1 revise applied, buyer 2 revise superseded', 'a wish that equals the order takes the one back that waited');

-- ── an order linked before the matches were kept ──
do $do$ begin perform pg_temp.joined('r', jsonb_build_array(pg_temp.line(71, 'Post', '2', '10'), pg_temp.line(72, 'Post', '3', '12'))); update public.interworkspace_orders set line_matches = '{}' where id = (select id from t where k = 'r');
  update public.interworkspace_orders o set line_matches = public.interworkspace_match_places(o.payload, o.purchase_order_id) where o.id = (select id from t where k = 'r'); perform pg_temp.must(pg_temp.sets('r', 72, '{"quantity": "4"}')); perform pg_temp.must(pg_temp.answer(2, 102, 'r', 'seller')); end $do$;
select is(pg_temp.bought('r') || ' ' || pg_temp.stands('r'), 'sent 3: 1 Post 2 1000, 2 Post 4 1200 in_sync', 'filled in by place, two lines of one text stay apart');

-- ── while the exchange rests, nobody reads how the other's document moves ──
create temp table snap (k text primary key, told jsonb);
-- keeps what a side reads now, and then says whether it still reads the same word for word
create or replace function pg_temp.keep(p_k text, n int, p_ws int) returns void language sql as $f$ insert into snap values (p_k, pg_temp.reads(n, p_ws, p_k)) $f$;
create or replace function pg_temp.kept(p_k text, n int, p_ws int) returns text language sql as $f$
  select case when s.told::text = pg_temp.reads(n, p_ws, p_k)::text then 'the same' else 'changed' end || case when s.told ? 'theirs' then ' with theirs' else '' end || ' ' || (s.told ->> 'sync_state') from snap s where s.k = p_k
$f$;
do $do$ declare v_k text; v_n int := 90; begin
  foreach v_k in array array['off1', 'off2', 'off3', 'end1', 'end2', 'end3'] loop v_n := v_n + 1; perform pg_temp.joined(v_k, jsonb_build_array(pg_temp.line(v_n, 'Vase ' || v_k, '2', '10'))); end loop;
  perform pg_temp.receive('off2', 1, '1'); perform pg_temp.receive('end2', 1, '1');
  perform pg_temp.flag(101, 'interWorkspaceOrders', false); perform pg_temp.keep('off1', 2, 102); perform pg_temp.must(pg_temp.sets('off1', 91, '{"unit_price": "12"}')); end $do$;
select is(pg_temp.kept('off1', 2, 102), 'the same in_sync', 'the function off at the seller: the buyer reads the same after a new revision');
do $do$ begin perform pg_temp.flag(101, 'interWorkspaceOrders', true); perform pg_temp.flag(102, 'interWorkspaceOrders', false); perform pg_temp.keep('off2', 1, 101); perform pg_temp.keep('off3', 1, 101);
  perform pg_temp.must(pg_temp.buyer_does('off2', 'close_purchase_order_rest_v1', 'One will do')); perform pg_temp.must(pg_temp.buyer_does('off3', 'cancel_purchase_order_v1', 'Not needed')); end $do$;
select is(pg_temp.kept('off2', 1, 101), 'the same in_sync', 'off at the buyer: the seller reads the same after the rest was closed');
select is(pg_temp.kept('off3', 1, 101), 'the same in_sync', 'and after the order was cancelled');
do $do$ begin perform pg_temp.flag(102, 'interWorkspaceOrders', true); end $do$;
select is((select string_agg(concat_ws(' ', r ->> 'sync_state', r ->> 'sync_reason', r #>> '{theirs,state}'), ', ' order by k) from (values ('off1', pg_temp.reads(2, 102, 'off1')), ('off2', pg_temp.reads(1, 101, 'off2')), ('off3', pg_temp.reads(1, 101, 'off3'))) v(k, r)),
  'diverged terms stands, diverged terms stands, diverged cancelled cancelled', 'on at both again, the two are compared and what differs shows');

-- ── one currency ──
do $do$ begin perform pg_temp.joined('cur1', jsonb_build_array(pg_temp.line(97, 'Lens', '2', '10')), p_confirm => false); perform pg_temp.joined('cur2', jsonb_build_array(pg_temp.line(98, 'Lens', '3', '10')), p_confirm => false);
  perform pg_temp.must(pg_temp.wish('cur2', jsonb_build_array(pg_temp.want('cur2', 1, '2'))));
  update public.workspaces set currency_code = 'CHF' where id = pg_temp.u(101); end $do$;
select ok(pg_temp.sets('cur1', 97, '{}') not like 'ERR%', 'a seller whose currency changed confirms its order');
select is(pg_temp.said('cur1') || ' ' || pg_temp.stands('cur1'), 'seller 1 revise pending pending_buyer', 'the same figures in another currency are other terms');
select is(pg_temp.answer(2, 102, 'cur1', 'seller')::jsonb ->> 'refusal', 'currency', 'which the purchase order does not take');
select is(pg_temp.stands('cur1') || ' ' || pg_temp.bought('cur1'), 'diverged currency sent 2: 1 Lens 2 1000', 'it stays as it is, and both read why');
select ok(pg_temp.sets('cur1', 97, '{"unit_price": "11"}') not like 'ERR%', 'a new revision goes through as well');
do $do$ begin perform pg_temp.must(pg_temp.answer(2, 102, 'cur1', 'seller', 'Not in this currency')); end $do$;
select is(pg_temp.stands('cur1'), 'diverged currency', 'refused by the buyer, the reason is the same');
select is(pg_temp.settles(1, 101, 'cur1', true) || ' ' || pg_temp.sold('cur1'), 'ERR DKQ19 currency confirmed: confirmed Lens 2 11', 'nor does the seller take terms of another currency: no draft is opened');
select ok(pg_temp.sets('cur2', 98, '{"quantity": "2"}') not like 'ERR%' and pg_temp.said('cur2') = 'buyer 1 revise pending, seller 1 revise pending' and pg_temp.bought('cur2') = 'sent 2: 1 Lens 3 1000',
  'the figures of a wish confirmed in another currency are not agreed');
do $do$ begin update public.workspaces set currency_code = 'EUR' where id = pg_temp.u(101); end $do$;

-- ── switched off, and a link that ended ──
do $do$ begin perform pg_temp.joined('s', jsonb_build_array(pg_temp.line(81, 'Vase', '2', '10'))); perform pg_temp.flag(102, 'interWorkspaceOrders', false); perform pg_temp.must(pg_temp.sets('s', 81, '{"quantity": "3"}')); end $do$;
select is(pg_temp.said('s'), 'nothing', 'with the function off at the buyer a confirmation tells nothing');
do $do$ begin perform pg_temp.flag(102, 'interWorkspaceOrders', true); end $do$;
select is(pg_temp.reads(1, 101, 's') ->> 'sync_state', 'diverged', 'switched on again, both read that they differ');
select is(pg_temp.settles(1, 101, 's', false)::jsonb ->> 'sync_state', 'pending_buyer', 'and the seller sends its terms');
do $do$ begin perform pg_temp.flag(101, 'interWorkspaceOrders', false); end $do$;
select is(pg_temp.answer(2, 102, 's', 'seller'), 'ERR DKQ22 feature', 'accepting needs the other side''s switch too');
select is(pg_temp.answer(2, 102, 's', 'seller', 'Not now'), 'ERR DKQ22 feature', 'and so does refusing');
select is(concat_ws(' ', pg_temp.reads(2, 102, 's') #>> '{changes,0,can_answer}', pg_temp.reads(2, 102, 's') #>> '{changes,0,terms,lines,0,quantity}', pg_temp.waits(2, 102)), 'false 3 0', 'what was sent stays readable, and is not asked');
select is(pg_temp.settles(2, 102, 's', false), 'ERR DKQ22 feature', 'nor are terms sent');
select is(pg_temp.wish('s', jsonb_build_array(pg_temp.want('s', 1, '1'))), 'ERR DKQ22 feature', 'or a wish');
do $do$ begin perform pg_temp.flag(101, 'interWorkspaceOrders', true); end $do$;
select is(pg_temp.answer(2, 102, 's', 'seller', 'Not now')::jsonb ->> 'state', 'refused', 'with both switched on it is refused');
do $do$ begin perform pg_temp.must(pg_temp.settles(1, 101, 's', true)); end $do$;
select ok(pg_temp.sold('s') like '%/ draft Vase 2 10' and pg_temp.stands('s') = 'pending_seller', 'the seller takes the buyer''s terms: an amended draft');
do $do$ begin perform pg_temp.must(pg_temp.confirm('s')); end $do$;
select is(pg_temp.stands('s') || ' ' || pg_temp.bought('s'), 'in_sync sent 2: 1 Vase 2 1000', 'and once it is confirmed both are equal, the purchase order unwritten');
do $do$ begin perform pg_temp.must(pg_temp.wish('s', jsonb_build_array(pg_temp.want('s', 1, '1')))); update public.party_links set state = 'revoked', revoked_at = now() where id = pg_temp.u(502); perform pg_temp.must(pg_temp.sets('s', 81, '{"quantity": "9"}')); end $do$;
select ok(pg_temp.said('s') like '%buyer 1 revise pending%' = false and pg_temp.said('s') not like '%seller 3%', 'a link that ended sends nothing');
select is(pg_temp.answer(1, 101, 's', 'buyer'), 'ERR DKQ22 no_link', 'and nothing is answered');
select is(pg_temp.answer(1, 101, 's', 'buyer', 'No'), 'ERR DKQ22 no_link', 'nor refused');
select is(pg_temp.settles(1, 101, 's', true), 'ERR DKQ22 no_link', 'nor taken');
do $do$ begin perform pg_temp.keep('end1', 2, 102); perform pg_temp.keep('end2', 1, 101); perform pg_temp.keep('end3', 1, 101); perform pg_temp.must(pg_temp.sets('end1', 94, '{"unit_price": "12"}'));
  perform pg_temp.must(pg_temp.buyer_does('end2', 'close_purchase_order_rest_v1', 'One will do')); perform pg_temp.must(pg_temp.buyer_does('end3', 'cancel_purchase_order_v1', 'Not needed')); end $do$;
select is(concat_ws(', ', pg_temp.kept('end1', 2, 102), pg_temp.kept('end2', 1, 101), pg_temp.kept('end3', 1, 101)), 'the same in_sync, the same in_sync, the same in_sync',
  'after the link ended each reads the same, whatever the other confirms, closes or cancels');
select is(concat_ws(' ', pg_temp.reads(1, 101, 'end1') ? 'mine', pg_temp.reads(1, 101, 'end1') ? 'payload'), 't t', 'its own terms and what was exchanged stay readable');
select is(pg_temp.bought('s') || ' / ' || pg_temp.sold('s'), 'sent 2: 1 Vase 2 1000 / confirmed: confirmed Vase 9 10', 'both documents stay');

select is(pg_temp.books(), (select before from money), 'no invoice, posting, payable or request came of any of it');

select * from finish();
rollback;
