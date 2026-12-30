-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The old records of a business that moved: asked, never deleted without a yes, taken back until the day, then deleted in pieces. "Seller"
-- (101) moves; "Buyer" (102) stays and shares a finished order with it; "Same owner" (105) belongs to the same person. Rolled back.
begin;
select no_plan();

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8517-%s', lpad((n + 509400000)::text, 12, '0'))::uuid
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
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'goes-' || n || '@deskilo.test', '',
       now(), now(), now() from generate_series(1, 6) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, vat_id, legal_id, street, city, postal_code, address,
                               role_permissions, feature_flags)
select pg_temp.u(w), t, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(o), 'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
       '4 avenue de Castelnau, 34120 Pézenas', '{"admin": ["issueInvoices"], "member": []}',
       '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "customerQuotes": true, "salesOrders": true, "purchases": true,
         "supplyExpenses": true, "purchaseOrders": true, "stockManagement": true, "interWorkspaceOrders": true, "goodsDelivery": true, "stockReturns": true, "invoiceCreditNotes": true}'
  from (values (101, 'Seller', 1), (102, 'Buyer', 2), (103, 'Third', 5), (104, 'Fourth', 4), (105, 'Same owner', 1)) x(w, t, o);
update public.workspaces set vat_regime_confirmed_at = now() where id in (pg_temp.u(101), pg_temp.u(102));
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'), (pg_temp.u(202), pg_temp.u(102), pg_temp.u(2), true, true, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(102), pg_temp.u(3), false, false, 'active', '2026-01-01'), (pg_temp.u(205), pg_temp.u(103), pg_temp.u(5), true, true, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(104), pg_temp.u(4), true, true, 'active', '2026-01-01'),
  (pg_temp.u(206), pg_temp.u(105), pg_temp.u(1), true, true, 'active', '2026-01-01'), (pg_temp.u(207), pg_temp.u(101), pg_temp.u(6), false, true, 'active', '2026-01-01'),
  (pg_temp.u(208), pg_temp.u(101), pg_temp.u(4), true, false, 'exited', '2026-01-01');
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


-- one order, shipped, booked in and over; then the two end their links
do $do$ begin
  perform pg_temp.ordered('a', '10'); perform pg_temp.ships('a', '10'); perform pg_temp.books('a', '10');
end $do$;
update public.billing_party_links set state = 'revoked', revoked_at = now() where id = pg_temp.u(501);
update public.party_links set state = 'revoked', revoked_at = now() where id = pg_temp.u(502);

-- keys of every kind, for the business that moves and for the other one of the same owner
insert into public.sites (id, workspace_id, name) select pg_temp.u(600 + n), pg_temp.u(n), 'Issuer' from unnest(array[101, 105]) n;
insert into public.accounting_connections (id, workspace_id, issuer_site_id, target_id, auth_kind)
select pg_temp.u(700 + n), pg_temp.u(n), pg_temp.u(600 + n), 'fixture', 'token' from unnest(array[101, 105]) n;
insert into public.payment_credentials (workspace_id, provider, config) select pg_temp.u(n), 'stripe', '{"key": "fixture-payment"}' from unnest(array[101, 105]) n;
insert into public.remote_link_invitations (workspace_id, link_id, generation, side, supplier_id, member_id, request_id, ticket_secret_id, expires_at)
select pg_temp.u(n), gen_random_uuid(), 1, 'seller', null, (select m.id from public.members m where m.workspace_id = pg_temp.u(n) and m.is_owner and m.status = 'active'), gen_random_uuid(),
       vault.create_secret('fixture-ticket', 'fixture-ticket-' || n), now() + interval '1 day' from unnest(array[101, 105]) n;
do $do$ declare n int; begin
  foreach n in array array[101, 105] loop
    perform vault.create_secret('fixture-value', public.accounting_secret_name(pg_temp.u(700 + n), 'access_token'));
    perform vault.create_secret('fixture-value', public.einvoice_secret_name(pg_temp.u(n), 'api_key'));
    perform vault.create_secret('fixture-value', public.counter_tse_secret_name(pg_temp.u(n), 'api_key'));
    perform vault.create_secret('fixture-value', public.counter_journal_key_secret_name(pg_temp.u(n)));
    perform vault.create_secret('fixture-value', public.purchase_order_mail_secret_name(pg_temp.u(n)));
  end loop;
end $do$;
-- the secrets in the vault that belong to the business n: by the names built from it, and the one its invitation names
create or replace function pg_temp.secrets(n int) returns bigint language sql as $f$
  select count(*) from vault.secrets s where s.name = 'fixture-ticket-' || n
      or strpos(s.name, pg_temp.u(n)::text) > 0 or strpos(s.name, pg_temp.u(700 + n)::text) > 0
$f$;

-- how many rows each table holds of the business n, leaving out what is empty
create or replace function pg_temp.held(n int) returns jsonb language plpgsql as $f$
declare r record; v bigint; o jsonb := '{}';
begin
  for r in select * from public.business_records_order() loop
    -- a shared order goes with the last of its two, so it is counted for either side
    r.condition := case r.table_name when 'interworkspace_orders' then 'workspace_id = any ($1) or buyer_workspace_id = any ($1)'
      when 'interworkspace_changes' then 'order_id in (select id from public.interworkspace_orders where workspace_id = any ($1) or buyer_workspace_id = any ($1))'
      when 'interworkspace_deliveries' then 'order_id in (select id from public.interworkspace_orders where workspace_id = any ($1) or buyer_workspace_id = any ($1))'
      else r.condition end;
    execute format('select count(*) from public.%I where %s', r.table_name, r.condition) into v using array[pg_temp.u(n)];
    if v > 0 then o := o || jsonb_build_object(r.table_name, v); end if;
  end loop;
  return o;
end $f$;
-- what person n hears of a function of the question: the state, or the refusal with its reason
create or replace function pg_temp.asks(n int, p_call text, p_aal text default 'aal2') returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', p_aal)::text, true);
  set local role authenticated;
  begin
    execute 'select ' || p_call into v;
    v := v::jsonb ->> 'state';
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || case when d like '{%' then d::jsonb ->> 'reason' end, '');
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
create or replace function pg_temp.answer(n int, p_yes boolean, p_name text default 'Seller', p_aal text default 'aal2', p_shop int default 101) returns text language sql as $f$
  select pg_temp.asks(n, format('public.business_old_records_answer_v1(%L, %L, %L)::text', pg_temp.u(p_shop), p_yes, p_name), p_aal)
$f$;
create or replace function pg_temp.state(n int, p_shop int default 101) returns text language sql as $f$
  select pg_temp.asks(n, format('public.business_old_records_v1(%L)::text', pg_temp.u(p_shop)), 'aal1')
$f$;
-- what the buyer reads of the orders it shares
create or replace function pg_temp.partner() returns jsonb language sql as $f$
  select pg_temp.must(pg_temp.as_user(2, format('select public.counterparts_v1(%L)::text', pg_temp.u(102))))
$f$;

select is(public.business_records_unjudged(), '{}', 'somebody decided about every table');
create table public.zz_new_thing (id int, business uuid);
create table public.zz_new_link (workspace_id uuid, partner_workspace_id uuid);
select is(public.business_records_unjudged(), '{zz_new_link,zz_new_thing}', 'a table nobody decided about is named');
drop table public.zz_new_thing, public.zz_new_link;
select is(public.business_secrets_unjudged(), '{}', 'somebody decided about every secret');
select is((select count(*) from public.business_secrets_judged() j where not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace
  and p.proname = j.function_name and p.prosrc ~ 'vault\.create_secret')), 0::bigint, 'and the list names only functions that store one');
create function public.zz_new_secret() returns uuid language sql as $f$ select vault.create_secret('fixture-value', 'zz') $f$;
select is(public.business_secrets_unjudged(), '{zz_new_secret}', 'a function that stores a new kind of secret is named');
drop function public.zz_new_secret();
select is(public.business_buckets_unjudged(), '{}', 'somebody decided about every place for files');
-- a hosted storage refuses a delete by SQL unless this is said
select set_config('storage.allow_delete_query', 'true', true);
insert into storage.buckets (id, name) values ('zz-new', 'zz-new');
select is(public.business_buckets_unjudged(), '{zz-new}', 'a new place for files is named');
delete from storage.buckets where id = 'zz-new';
select is(public.business_keys_unjudged(), '{}', 'somebody decided about every key through which a partner or a person would lose something');
alter table public.presence add column zz uuid references public.members (id) on delete set null;
select is(public.business_keys_unjudged(), '{presence.zz}', 'a new key that would empty a row of a person is named');
alter table public.presence drop column zz;
select is((select count(*) from public.business_keys_judged() j where not exists (select 1 from pg_constraint c join pg_attribute a on a.attrelid = c.conrelid and a.attnum = any (c.conkey)
  where c.contype = 'f' and c.confdeltype in ('c', 'n', 'd') and c.conrelid = to_regclass('public.' || j.table_name) and a.attname = j.column_name)), 0::bigint, 'and the list names only keys that are there');
create table public.zz_visits (workspace_id uuid, site_id uuid references public.sites (id) on delete set null);

-- ── before the question ──
select is(pg_temp.answer(1, true), 'ERR DKR27 not_moved', 'a business that has not moved is not asked about');
insert into public.platform_admins (user_id) values (pg_temp.u(5)) on conflict do nothing;
insert into public.business_departures (id, business_id, business_name, place_id, to_server, to_address, to_label, to_country, to_key, hand_back_print, released_at, copy_print, copy_rows, copy_files, copied_at)
values (pg_temp.u(901), pg_temp.u(101), 'Seller', pg_temp.u(902), pg_temp.u(903), 'https://new.example.test', 'New server', 'FR', 'fixture-key',
        public.business_move_print('fixture-back'), now() - interval '10 days', repeat('a', 64), 500, 2, now() - interval '10 days');
insert into public.businesses_at_rest (workspace_id, rested_at, reason) values (pg_temp.u(101), now() - interval '10 days', 'moved_away');
select set_config('deskilo.at_rest', '', true);
select is(pg_temp.state(1), 'waits', 'ten days after the move nothing is asked');
select is(pg_temp.answer(1, true), 'ERR DKR27 not_asked', 'and a yes comes too early');
select public.business_old_records_go();
select is((select count(*) from public.business_old_records), 0::bigint, 'nobody is told yet');
update public.business_departures set released_at = now() - interval '24 days' where id = pg_temp.u(901);
select is(pg_temp.state(1), 'soon', 'seven days before, the owner reads that the question comes');
select public.business_old_records_go();
select is(jsonb_array_length(public.business_old_records_recipients_v1(pg_temp.u(901), 'question') -> 'members'), 2, 'the people are told before the question');
select is(public.business_old_records_recipients_v1(pg_temp.u(901), 'question'), null, 'once');
update public.business_old_records set asks_at = now() - interval '1 minute';

-- ── who may answer ──
select is(pg_temp.state(1), 'asks', 'then the owner is asked');
select is(pg_temp.answer(1, true, 'Seller', 'aal1'), 'ERR DKR27 second_factor', 'a yes needs the second factor');
select is(pg_temp.answer(6, true), 'ERR DKR27 not_owner', 'an administrator does not answer');
select is(pg_temp.answer(5, true), 'ERR DKR27 not_owner', 'the operator does not answer');
select is(pg_temp.answer(4, true), 'ERR DKR27 not_owner', 'nor somebody who owns the business no more');
select is(pg_temp.state(5), 'ERR DKR27 not_owner', 'nor read the page of the owner');
select is(pg_temp.answer(1, true, 'Same owner', 'aal2', 105), 'ERR DKR27 not_moved', 'the other business of the owner has not moved');
select is(pg_temp.answer(1, true, 'seller?'), 'ERR DKR27 name', 'the name has to be typed');
update public.business_departures set copied_at = null where id = pg_temp.u(901);
select is(pg_temp.answer(1, true), 'ERR DKR27 not_moved', 'without the receipt of a copy nothing is deleted');
update public.business_departures set copied_at = released_at, ended_at = now(), ended_how = 'handed_back' where id = pg_temp.u(901);
select is(pg_temp.answer(1, true), 'ERR DKR27 not_moved', 'nor after a hand-back');
update public.business_departures set ended_at = null, ended_how = null where id = pg_temp.u(901);
insert into public.business_late_payments (workspace_id, provider, number, kind, by_itself, arrived_on) values (pg_temp.u(101), 'stripe', 'fixture-late', 'refund', false, pg_temp.today());
select is(pg_temp.answer(1, true), 'ERR DKR27 file_first', 'a late payment is saved first');
select is(pg_temp.as_user(1, format('select public.business_old_records_file_v1(%L)::text', pg_temp.u(101)))::jsonb #>> '{late_payments,0,number}', 'fixture-late', 'the file holds it');
select is(pg_temp.asks(1, format('public.business_old_records_file_done_v1(%L, 1)::text', pg_temp.u(101))), 'asks', 'the owner saved it');

-- ── yes, back, no, yes ──
select is(pg_temp.answer(1, true), 'agreed', 'yes');
create temp table yes as select goes_at, asks_at from public.business_old_records;
select is(pg_temp.answer(1, true), 'agreed', 'a second yes answers the same');
select is((select goes_at from public.business_old_records), (select goes_at from yes), 'and moves no day');
select is((select goes_at from public.business_old_records), now() + interval '7 days', 'it takes effect after seven days');
select public.business_old_records_go();
select is(pg_temp.state(1), 'agreed', 'not before');
select is(pg_temp.answer(1, false), 'waits', 'it is taken back');
select is((select asks_at from public.business_old_records), now() + interval '30 days', 'and asked again after the same time');
update public.business_old_records set asks_at = now();
select pg_temp.asks(1, format('public.business_old_records_file_done_v1(%L, 1)::text', pg_temp.u(101)));
select is(pg_temp.answer(1, true), 'agreed', 'yes again');
update public.business_old_records set goes_at = now();
insert into public.business_late_payments (workspace_id, provider, number, kind, by_itself, arrived_on) values (pg_temp.u(101), 'stripe', 'fixture-later', 'refund', false, pg_temp.today());
select public.business_old_records_go();
select is((select began_at from public.business_old_records), null, 'something came after the file was saved: nothing begins');
select is((select trouble from public.business_old_records), 'file', 'and the operator reads why');
select pg_temp.asks(1, format('public.business_old_records_file_done_v1(%L, null)::text', pg_temp.u(101)));
insert into storage.buckets (id, name) values ('zz-new', 'zz-new');
select public.business_old_records_go();
select is((select (began_at, trouble)::text from public.business_old_records), '(,"buckets: zz-new")', 'a place for files nobody judged: nothing begins');
delete from storage.buckets where id = 'zz-new';
insert into public.zz_visits values (pg_temp.u(105), pg_temp.u(701)), (pg_temp.u(101), pg_temp.u(701));
select public.business_old_records_go();
select is((select (began_at, trouble)::text from public.business_old_records), '(,"keys: zz_visits.site_id")', 'a row of another business would change without a word: nothing begins');
delete from public.zz_visits where workspace_id = pg_temp.u(105);
-- two people of the directory: one is named by nothing but this business, the other by a table that came later
insert into public.directory_people (id) values (pg_temp.u(801)), (pg_temp.u(802));
select set_config('deskilo.party_link', 'on', true), set_config('deskilo.rest_lets', pg_temp.u(101)::text, true);
insert into public.suppliers (id, workspace_id, supplier_number, name, person_id) values (pg_temp.u(411), pg_temp.u(101), 'S8', 'Only here', pg_temp.u(801)), (pg_temp.u(412), pg_temp.u(101), 'S9', 'Also there', pg_temp.u(802));
select set_config('deskilo.rest_lets', '', true);
alter table public.presence add column zz_person uuid references public.directory_people (id) on delete set null;
insert into public.presence (user_id, zz_person) values (pg_temp.u(2), pg_temp.u(802));

-- ── it runs, in pieces ──
create temp table before as select pg_temp.held(102) as buyer, pg_temp.held(105) as same_owner, pg_temp.held(101) as seller, pg_temp.partner() as partner;
insert into storage.objects (bucket_id, name) values ('floor-plans', pg_temp.u(101) || '/plan.png'), ('floor-plans', pg_temp.u(101) || '/second.png'),
  ('invoice-originals', pg_temp.u(101) || '/third.pdf'), ('floor-plans', pg_temp.u(102) || '/plan.png'), ('avatars', pg_temp.u(1) || '/face.png');
select ok((select count(*) from before, jsonb_object_keys(seller)) > 20, 'the business has rows in many tables');
select is(pg_temp.secrets(101), 6::bigint, 'and six secrets in the vault');
select is(public.business_old_records_go(40) ->> 'state', 'rows', 'a first piece');
select is((select rows_gone from public.business_old_records), 40::bigint, 'of so many rows');
select is((select done_at from public.business_old_records), null, 'it is not done after a part');
select is(pg_temp.answer(1, false), 'ERR DKR27 not_owner', 'nothing is taken back any more');
select is((select count(*) from public.members where user_id is not null and workspace_id = pg_temp.u(101)), 0::bigint, 'nobody opens it any more');
insert into public.business_move_passes (operator, pass_print, until) values (pg_temp.u(5), public.business_move_print('fixture-pass'), now() + interval '15 minutes');
select is(public.business_move_wake('fixture-pass', pg_temp.u(101), pg_temp.u(902), 'fixture-back') ->> 'reason', 'records_go', 'a hand-back is refused while it runs');
do $do$ declare i int := 0; begin
  while i < 60 and public.business_old_records_go(400) ->> 'state' = 'rows' loop i := i + 1; end loop;
end $do$;
select is(pg_temp.held(101), '{"interworkspace_orders": 1, "interworkspace_deliveries": 1}'::jsonb, 'every row of the business is gone but the order its partner keeps');
select is((select trouble from public.business_old_records), null, 'nothing stood in the way');
select is((select done_at from public.business_old_records), null, 'the files are still there: it is not done');
create temp table claim as select * from public.business_old_files_claim_v1(900);
select is((select files from claim), jsonb_build_array(jsonb_build_object('bucket', 'floor-plans', 'name', pg_temp.u(101) || '/plan.png'),
  jsonb_build_object('bucket', 'floor-plans', 'name', pg_temp.u(101) || '/second.png'), jsonb_build_object('bucket', 'invoice-originals', 'name', pg_temp.u(101) || '/third.pdf')),
  'the maintenance function is given its files and no other');
select is((select count(*) from public.business_old_files_claim_v1(900)), 0::bigint, 'and no second run beside it');
select is(public.business_old_records_go() ->> 'state', 'files', 'while a file is there, it goes on');
-- the store takes the first and the third, the second fails
delete from storage.objects where name in (pg_temp.u(101) || '/plan.png', pg_temp.u(101) || '/third.pdf');
select is(public.business_old_records_go() ->> 'state', 'files', 'the second of three files failed: it goes on');
select is((select done_at from public.business_old_records), null, 'and is not called done');
update public.maintenance_state set lease_until = now() - interval '1 minute' where job = 'old-records-files';
select is((select files from public.business_old_files_claim_v1(900)), jsonb_build_array(jsonb_build_object('bucket', 'floor-plans', 'name', pg_temp.u(101) || '/second.png')),
  'the next night it is given the one that is left');
delete from storage.objects where name = pg_temp.u(101) || '/second.png';
select is(public.business_old_records_go() ->> 'state', 'done', 'done with the last file');
select is(public.business_old_records_go() ->> 'state', 'nothing', 'and nothing after that');

select is(pg_temp.secrets(101), 0::bigint, 'no secret of the business is left in the vault');
select is(pg_temp.secrets(105), 6::bigint, 'every secret of the other business is');
select is((select array_agg(p.workspace_id) from public.payment_credentials p where p.workspace_id in (pg_temp.u(101), pg_temp.u(105))), array[pg_temp.u(105)],
  'the payment keys went with their row, and those of the other business did not');

-- ── what stays ──
select is(pg_temp.held(102), (select buyer from before), 'the partner has every row it had, table by table');
select is(pg_temp.held(105), (select same_owner from before), 'the other business of the owner too');
select is(pg_temp.partner(), (select partner from before), 'the partner reads its finished order as before');
select ok((select partner #>> '{0,partner_name}' from before) = 'Seller', 'with the name of the business that moved');
select is((select count(*) from pg_trigger t join pg_class c on c.oid = t.tgrelid where c.relnamespace = 'public'::regnamespace and t.tgenabled = 'D'), 0::bigint, 'every trigger is on again');
select is(pg_temp.as_user(3, format('select public.business_moved_v1(%L)::text', pg_temp.u(101)))::jsonb ->> 'address', 'https://new.example.test', 'who asks for it reads where it is');
select is(pg_temp.as_user(3, format('select public.business_moved_v1(%L)::text', pg_temp.u(199))) like 'ERR DKN01%', true, 'a number nobody had is refused');
select is((select people from public.business_old_records), null, 'the server keeps no person of it');
select lives_ok(format('delete from auth.users where id = %L', pg_temp.u(6)), 'a sign-in that belonged to it can be deleted');
select is(pg_temp.asks(5, 'jsonb_build_object(''state'', public.operator_old_records_v1() #>> ''{0,name}'')::text'), 'Seller', 'the operator reads which business it was');
select is((select array_agg(p.id) from public.directory_people p where p.id in (pg_temp.u(801), pg_temp.u(802))), array[pg_temp.u(802)], 'a person goes when no key of any table names them');
select is((select p.zz_person from public.presence p where p.user_id = pg_temp.u(2)), pg_temp.u(802), 'and stays, with the row that names them, when one does');
select is((select count(*) from storage.objects where bucket_id = 'avatars' and name like pg_temp.u(1) || '%'), 1::bigint, 'the picture of a person stays');

-- ── an error nobody expected, for one business ──
create function public.zz_breaks() returns trigger language plpgsql as $f$
begin
  if coalesce(to_jsonb(old) ->> 'workspace_id', to_jsonb(new) ->> 'business_id') in (pg_temp.u(103)::text, pg_temp.u(104)::text) then
    raise exception 'name of a customer' using errcode = 'ZZ001';
  end if;
  return coalesce(old, new);
end $f$;
create trigger zz_breaks before insert on public.business_names_kept for each row execute function public.zz_breaks();
insert into public.business_departures (id, business_id, business_name, place_id, to_server, to_address, to_label, to_country, to_key, hand_back_print, released_at, copy_print, copy_rows, copy_files, copied_at)
select pg_temp.u(800 + n), pg_temp.u(n), 'Moved ' || n, pg_temp.u(810 + n), pg_temp.u(903), 'https://new.example.test', 'New server', 'FR', 'fixture-key',
       public.business_move_print('fixture-back'), now() - interval '50 days', repeat('a', 64), 500, 2, now() - interval '50 days' from unnest(array[103, 104, 105]) n;
insert into public.businesses_at_rest (workspace_id, rested_at, reason) select pg_temp.u(n), now() - interval '50 days', 'moved_away' from unnest(array[103, 104, 105]) n;
select set_config('deskilo.at_rest', '', true);
insert into public.business_old_records (departure_id, asks_at, told_at, agreed_at, goes_at, file_waived_at)
select pg_temp.u(800 + n), now() - interval '9 days', now(), now() - interval '8 days', now() - interval '1 day' - n * interval '1 minute', now() from unnest(array[103, 104, 105]) n;
create or replace function pg_temp.far(n int) returns text language sql as $f$
  select (x.began_at is not null, x.rows_gone_at is not null, x.trouble)::text from public.business_old_records x where x.departure_id = pg_temp.u(800 + n)
$f$;
create temp table step as select public.business_old_records_go(400) as v;
select is(pg_temp.far(103) || pg_temp.far(104), '(f,f,"error: ZZ001")(f,f,"error: ZZ001")', 'an error nobody expected is kept with its code, and with no word of a record');
select is(pg_temp.far(105) like '(t,%', true, 'and the third business begins in the same call');
drop trigger zz_breaks on public.business_names_kept;
create trigger zz_breaks before delete on public.sites for each row execute function public.zz_breaks();
alter table public.sites enable always trigger zz_breaks;
select set_config('deskilo.rest_lets', pg_temp.u(103)::text, true);
insert into public.sites (id, workspace_id, name) values (pg_temp.u(703), pg_temp.u(103), 'Breaks');
do $do$ declare i int := 0; begin
  perform public.business_old_records_go();
  while i < 90 and exists (select 1 from public.business_old_records x where x.done_at is null and x.trouble is null) loop perform public.business_old_records_go(); i := i + 1; end loop;
end $do$;
select is(pg_temp.far(103), '(t,f,"error: sites ZZ001")', 'a table that refuses is named, the business is not done');
select is(pg_temp.held(103), '{"sites": 1, "workspaces": 1}'::jsonb, 'and everything beside it went');
select is(pg_temp.far(104) || pg_temp.far(105), '(t,t,)(t,t,)', 'the others go to their end');
select is((select count(*) from pg_trigger t join pg_class c on c.oid = t.tgrelid where c.relnamespace = 'public'::regnamespace and t.tgenabled = 'D'), 0::bigint, 'and after an error every trigger is on again');

-- ── a restored backup brings a business back ──
-- 104: deleted for good, its rows are here again and open. 105: deleted for good, and it has moved back the proper way since. 101 stays gone.
create or replace function pg_temp.back() returns text language sql as $f$
  select coalesce(string_agg(b.name || ' ' || b.address || ' ' || b.at_rest, ', ' order by b.name), 'none') from public.businesses_back() b
$f$;
create or replace function pg_temp.listed() returns text language sql as $f$
  select pg_temp.as_user(5, 'select string_agg(coalesce(x ->> ''back'', ''-''), '' '' order by x ->> ''name'') from jsonb_array_elements(public.operator_old_records_v1()) x')
$f$;
select is(pg_temp.back(), 'none', 'a business at rest, or one whose records are gone, did not come back');
update public.business_old_records set done_at = now(), trouble = null where departure_id in (pg_temp.u(904), pg_temp.u(905));
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by)
select pg_temp.u(n), t, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(o) from (values (104, 'Fourth & Co', 4), (105, 'Same owner', 1)) x(n, t, o);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(214), pg_temp.u(104), pg_temp.u(4), true, true, 'active', '2026-01-01');
insert into public.business_places (business_id, server, address, label, country, publishable_key, hand_back, move_id, copy_print, release_print, arrived_at, started_at)
values (pg_temp.u(105), public.installation_id(), 'https://old.example.test', 'Old server', 'FR', 'fixture-key', 'fixture-back', pg_temp.u(995), repeat('b', 64), repeat('c', 64), now(), now());
select is(pg_temp.back(), 'Fourth & Co https://new.example.test false', 'the restored one is named with its new server; the one that moved back is not');
select is(pg_temp.listed(), '- false - -', 'and the operator reads beside it that it is open');
select public.business_old_records_go();
select is(pg_temp.back(), 'Fourth & Co https://new.example.test true', 'the server puts it to rest again, and still names it');
select is(pg_temp.listed(), '- true - -', 'the operator reads that it is at rest');
select is((select reason from public.businesses_at_rest where workspace_id = pg_temp.u(104)), 'moved_away', 'as a business that lives elsewhere');
select is(exists (select 1 from public.businesses_at_rest where workspace_id = pg_temp.u(105)), false, 'the one that moved back stays open');
select is((select (x.agreed_at, x.began_at, x.rows_gone_at, x.done_at, x.rows_gone, x.asks_at > now())::text from public.business_old_records x where x.departure_id = pg_temp.u(904)),
          '(,,,,0,t)', 'the old yes does not count for it: its owner is asked again before anything goes');
select is(pg_temp.as_user(4, format('select public.business_moved_v1(%L) ->> ''address''', pg_temp.u(104))), 'https://new.example.test', 'its people read where it lives');
select public.business_old_records_go();
select is((select count(*) from public.database_authority_audit where action = 'business_came_back'), 1::bigint, 'noted once');
-- a yes that was given, and then the rest was lost: the yes falls
update public.business_old_records set agreed_at = now(), goes_at = now() + interval '7 days', file_waived_at = now() where departure_id = pg_temp.u(904);
delete from public.businesses_at_rest where workspace_id = pg_temp.u(104);
select set_config('deskilo.at_rest', '', true);
select public.business_old_records_go();
select is((select (x.agreed_at, x.goes_at, x.file_waived_at)::text from public.business_old_records x where x.departure_id = pg_temp.u(904)), '(,,)', 'somebody could work in it meanwhile: the owner decides anew');

-- ── it is here again before its files went, and it cannot be put to rest ──
-- 104 came back with a backup, 105 by a move of its own; 103 is another one of the same night, whose rows can go now.
drop trigger zz_breaks on public.sites;
create function public.zz_no_rest() returns trigger language plpgsql as $f$ begin raise exception 'busy' using errcode = '55P03'; end $f$;
delete from public.businesses_at_rest where workspace_id = pg_temp.u(104);
select set_config('deskilo.at_rest', '', true);
create trigger zz_no_rest before insert on public.businesses_at_rest for each row execute function public.zz_no_rest();
update public.business_old_records set agreed_at = now(), goes_at = now(), began_at = now(), rows_gone_at = now(), done_at = null, trouble = null, back_at = null,
       rooms = array[case departure_id when pg_temp.u(904) then pg_temp.u(104) else pg_temp.u(105) end] where departure_id in (pg_temp.u(904), pg_temp.u(905));
insert into storage.objects (bucket_id, name) values ('floor-plans', pg_temp.u(104) || '/kept.png'), ('floor-plans', pg_temp.u(105) || '/kept.png');
create or replace function pg_temp.claimed() returns table (token uuid, n bigint) language plpgsql as $f$
begin
  update public.maintenance_state set lease_until = now() - interval '1 minute' where job = 'old-records-files';
  return query select c.lease_token, (select count(*) from jsonb_array_elements(c.files) x where x ->> 'name' like '%/kept.png') from public.business_old_files_claim_v1(900) c;
end $f$;
select is((select n from pg_temp.claimed()), 0::bigint, 'no file of a business that is here again is given out');
do $do$ declare i int := 0; begin
  while i < 90 and exists (select 1 from public.business_old_records x where x.departure_id = pg_temp.u(903) and x.done_at is null) loop perform public.business_old_records_go(); i := i + 1; end loop;
end $do$;
select isnt((select done_at from public.business_old_records where departure_id = pg_temp.u(903)), null, 'another business of the same night goes to its end');
select is((select count(*) from public.businesses_at_rest where workspace_id = pg_temp.u(104)), 0::bigint, 'the rest did not succeed');
select is((select string_agg(coalesce(x.trouble, '-') || ' ' || (x.done_at is null), ', ' order by x.departure_id) from public.business_old_records x where x.departure_id in (pg_temp.u(904), pg_temp.u(905))),
          'back true, back true', 'the operator reads what is in the way, and neither is called done');
select is(public.business_old_records_step(pg_temp.u(904), 400, 3) ->> 'state', 'back', 'its next piece deletes nothing');
delete from storage.objects where name = pg_temp.u(105) || '/kept.png';
select is(public.business_old_records_step(pg_temp.u(905), 400, 3) ->> 'state', 'back', 'without a file it is not called done either');
-- gone again: the files go, but not one that was given out before the business came back once more
create or replace function pg_temp.away() returns void language plpgsql as $f$
begin
  -- as a restore does it: no trigger and no key looks
  set local session_replication_role = replica;
  delete from public.members where workspace_id = pg_temp.u(104);
  delete from public.workspaces where id = pg_temp.u(104);
  set local session_replication_role = origin;
end $f$;
create temp table was as select * from public.workspaces where id = pg_temp.u(104);
select pg_temp.away();
create temp table given as select * from pg_temp.claimed();
select is((select n from given), 1::bigint, 'the business is gone again: its file is given out');
select is(public.business_old_files_still_v1((select token from given), 'floor-plans', array[pg_temp.u(104) || '/kept.png', pg_temp.u(102) || '/kept.png']),
          array[pg_temp.u(104) || '/kept.png'], 'asked just before it is deleted: it may go, a file of another business may not');
select is(public.business_old_files_still_v1(gen_random_uuid(), 'floor-plans', array[pg_temp.u(104) || '/kept.png']), '{}'::text[], 'not for a run without the lease');
do $do$ declare v text := (select string_agg(quote_ident(a.attname), ', ') from pg_attribute a
  where a.attrelid = 'public.workspaces'::regclass and a.attnum > 0 and not a.attisdropped and a.attgenerated = ''); begin
  set local session_replication_role = replica;
  execute format('insert into public.workspaces (%s) select %s from was', v, v);
  set local session_replication_role = origin;
end $do$;
select is(public.business_old_files_still_v1((select token from given), 'floor-plans', array[pg_temp.u(104) || '/kept.png']), '{}'::text[], 'it came back between the claim and the batch: the file stays');
select pg_temp.away();
delete from storage.objects where name = pg_temp.u(104) || '/kept.png';
do $do$ begin perform public.business_old_records_go(); end $do$;
select is((select (x.done_at is not null, x.trouble)::text from public.business_old_records x where x.departure_id = pg_temp.u(904)), '(t,)', 'and then it is done');
select * from finish();
rollback;
