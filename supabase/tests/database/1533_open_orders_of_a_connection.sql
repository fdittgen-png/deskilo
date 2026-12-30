-- SPDX-License-Identifier: AGPL-3.0-or-later
-- How many orders of one connection may wait for an answer, seen from the supplier; the buyer's server is imitated. At the number
-- the next order is answered with a reason and leaves nothing; one that is there already is answered as ever; an answer or a way
-- back makes room; the number counts for one connection alone and can be raised and lowered. Rolled back.
begin;
select plan(40);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8533-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create temp table kept (k text primary key, v text);
grant all on kept to public;
-- a value kept for later, and read again
create or replace function pg_temp.keep(p_k text, p_v text) returns void language sql as $f$
  insert into kept values (p_k, p_v) on conflict (k) do update set v = excluded.v
$f$;
create or replace function pg_temp.v(p_k text) returns text language sql volatile as $f$ select v from kept where k = p_k $f$;
-- a statement as person n: its answer, or ERR, the code and the detail
create or replace function pg_temp.as_user(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := btrim('ERR ' || sqlstate || ' ' || coalesce(nullif(d, ''), sqlerrm));
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
grant execute on function pg_temp.u(int), pg_temp.v(text) to authenticated;
-- the connection the next message goes over: that of the first customer, unless another was chosen
create or replace function pg_temp.link() returns uuid language plpgsql as $f$ begin return coalesce(pg_temp.v('link')::uuid, pg_temp.u(50)); end $f$;
-- the other server sends a message of kind p_kind under the event p_event, signed with the key of the link
create or replace function pg_temp.told(p_kind text, p_event int, p_content jsonb, p_key text default repeat('b', 64)) returns jsonb language plpgsql as $f$
declare
  v_body text := (p_content || jsonb_build_object('method', 'hmac-sha256-v1', 'kind', p_kind, 'link_id', pg_temp.link(), 'generation', 1, 'sequence', p_event))::text;
  h jsonb;
begin
  h := jsonb_build_object('x-deskilo-protocol', '1', 'x-deskilo-purpose', 'business_link', 'x-deskilo-source', pg_temp.u(90), 'x-deskilo-target', public.installation_id(),
    'x-deskilo-event', pg_temp.u(p_event), 'x-deskilo-timestamp', floor(extract(epoch from now()))::bigint::text,
    'x-deskilo-digest', encode(extensions.digest(convert_to(v_body, 'UTF8'), 'sha256'), 'hex'), 'x-deskilo-key', 'link:' || pg_temp.link() || ':1:accepting-to-inviting');
  return public.business_inbox_accept('POST', '/business-inbox', h || jsonb_build_object('x-deskilo-signature', encode(extensions.hmac(
    convert_to(public.federation_signing_input('POST', '/business-inbox', 'business_link', pg_temp.u(90), public.installation_id(), pg_temp.u(p_event),
      (h ->> 'x-deskilo-timestamp')::bigint, h ->> 'x-deskilo-digest', h ->> 'x-deskilo-key'), 'UTF8'), convert_to(p_key, 'UTF8'), 'sha256'), 'hex')),
    encode(convert_to(v_body, 'UTF8'), 'base64'));
end $f$;
-- a business of person 1 with every function on
create or replace function pg_temp.business(p_name text, p_request int) returns uuid language plpgsql as $f$
declare v uuid;
begin
  perform pg_temp.as_user(1, format('select public.create_workspace_once(%L, %L, ''FR'', ''EUR'', ''Europe/Paris'', ''dev'', false, ''{}'')::text', pg_temp.u(p_request), p_name));
  update public.workspaces set feature_flags = feature_flags || (select jsonb_object_agg(feature_key, true) from public.feature_registry_entries where countries is null)
   where name = p_name returning id into v;
  return v;
end $f$;
-- the link u(50) of a business with one on the other server, as both have agreed to it
create or replace function pg_temp.linked(p_ws uuid, p_side text, p_party uuid) returns void language sql as $f$
  insert into public.remote_business_links (link_id, workspace_id, inviting, side, supplier_id, member_id, state, peer_origin, peer_installation_id, peer_trade_business_id, peer_name, peer_environment,
    keys_since, active_at, agreed_at, out_key_id, out_secret_id, in_key_id, in_secret_id)
  values (pg_temp.link(), p_ws, true, p_side, case p_side when 'buyer' then p_party end, case p_side when 'seller' then p_party end, 'active', 'https://b.example.org', pg_temp.u(90), gen_random_uuid(), 'Other GmbH',
    public.business_environment(p_ws), now(), now(), now(), 'link:' || pg_temp.link() || ':1:inviting-to-accepting', public.remote_link_secret_put(repeat('a', 64)), 'link:' || pg_temp.link() || ':1:accepting-to-inviting', public.remote_link_secret_put(repeat('b', 64)))
$f$;
do $do$
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'order-' || n || '@deskilo.test', '', now(), now(), now() from generate_series(1, 2) n;
  insert into public.platform_admins (user_id) values (pg_temp.u(1));
  delete from public.push_config;
  insert into public.push_config (id, functions_url, anon_key) values (true, 'https://a.example.org/functions/v1', 'anon');
  perform pg_temp.as_user(1, $q$select public.instance_linked_servers_set_v1(array['https://b.example.org'])::text$q$);
end $do$;

-- a line of an order
create or replace function pg_temp.line(n int, p_code text, p_more jsonb default '{}') returns jsonb language sql as $f$
  select jsonb_strip_nulls(jsonb_build_object('id', pg_temp.u(n), 'description', 'Line ' || n, 'quantity', '2', 'unit_price_cents', 1500, 'article_code', p_code, 'unit', (select jsonb_build_object('code', w.code, 'label', w.label) from public.workspace_units w where w.workspace_id = pg_temp.v('ws')::uuid and not w.archived order by w.code limit 1)) || p_more) $f$;
-- the buyer's server sends the order p_ref with these lines, and p_more in the terms or in the message
create or replace function pg_temp.place(p_ref int, p_event int, p_lines jsonb, p_terms jsonb default '{}', p_more jsonb default '{}') returns jsonb language plpgsql as $f$
declare v jsonb := jsonb_build_object('reference', 'BC-7', 'currency', 'EUR', 'lines', p_lines) || p_terms;
begin
  return pg_temp.told('order.place', p_event, jsonb_build_object('order_ref', pg_temp.u(p_ref), 'terms', v, 'fingerprint', encode(sha256(convert_to(v::text, 'UTF8')), 'hex')) || p_more);
end $f$;
-- the sales order an order made
create or replace function pg_temp.sale(p_ref int) returns uuid language plpgsql as $f$ begin return (select o.sales_order_id from public.remote_orders o where o.order_ref = pg_temp.u(p_ref)); end $f$;
create or replace function pg_temp.stands(p_ref int) returns text language plpgsql as $f$ begin return (select concat_ws(' ', o.state, o.reason, coalesce(s.status, 'none')) from public.remote_orders o left join public.customer_orders s on s.id = o.sales_order_id where o.order_ref = pg_temp.u(p_ref)); end $f$;
create or replace function pg_temp.confirmed(p_ref int, p_fingerprint text default null) returns text language plpgsql as $f$ begin return (select pg_temp.as_user(1, format('select public.remote_order_confirm_v1(%L, %L, %L) ->> ''state''', pg_temp.sale(p_ref),
    coalesce(p_fingerprint, (select o.fingerprint from public.remote_orders o where o.order_ref = pg_temp.u(p_ref))), gen_random_uuid()))); end $f$;
create or replace function pg_temp.declined(p_ref int, p_reason text, p_request int) returns text language plpgsql as $f$ begin return (select pg_temp.as_user(1, format('select public.remote_order_decline_v1(%L, %L, %L) ->> ''state''', pg_temp.sale(p_ref), p_reason, pg_temp.u(p_request)))); end $f$;
do $do$
begin
  perform pg_temp.keep('ws', pg_temp.business('Seller 1533', 5)::text);
  update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": false}', street = '1 rue du Quai', city = 'Pezenas', postal_code = '34120', address = '1 rue du Quai', vat_regime_confirmed_at = now() where id = pg_temp.v('ws')::uuid;
  insert into public.members (id, workspace_id, status) values (pg_temp.u(12), pg_temp.v('ws')::uuid, 'customer');
  insert into public.billing_parties (member_id, workspace_id, first_name, last_name, country_code) values (pg_temp.u(12), pg_temp.v('ws')::uuid, 'Sophie', 'Martin', 'FR');
  insert into public.services (id, workspace_id, name, price_cents, stockable, sellable, inventory_unit, vat_rate_id) select pg_temp.u(n), pg_temp.v('ws')::uuid, 'Item ' || n, 100, true, true,
    (select w.code from public.workspace_units w where w.workspace_id = pg_temp.v('ws')::uuid and not w.archived order by w.code limit 1), (select r.id from public.vat_rates r where r.workspace_id = pg_temp.v('ws')::uuid and r.active order by r.id limit 1) from generate_series(20, 22) n;
  insert into public.item_variants (id, workspace_id, item_id, canonical) values (pg_temp.u(31), pg_temp.v('ws')::uuid, pg_temp.u(21), 'm'), (pg_temp.u(32), pg_temp.v('ws')::uuid, pg_temp.u(21), 'l');
  insert into public.item_codes (workspace_id, item_id, code, kind) values (pg_temp.v('ws')::uuid, pg_temp.u(20), 'ONE', 'own'), (pg_temp.v('ws')::uuid, pg_temp.u(21), 'SIZED', 'own');
  insert into public.customer_item_codes (workspace_id, customer_id, item_id, code, kind) values (pg_temp.v('ws')::uuid, pg_temp.u(12), pg_temp.u(20), 'HERS', 'reference'),
    (pg_temp.v('ws')::uuid, pg_temp.u(12), pg_temp.u(21), 'TWO', 'reference'), (pg_temp.v('ws')::uuid, pg_temp.u(12), pg_temp.u(22), 'TWO', 'barcode');
  perform pg_temp.linked(pg_temp.v('ws')::uuid, 'seller', pg_temp.u(12));
end $do$;

-- the number the business chooses
create or replace function pg_temp.limit_to(n int) returns text language plpgsql as $f$ begin return pg_temp.as_user(1, format('select public.set_setting(%L, ''sales.open_orders_per_connection'', %L::jsonb, null)::text', pg_temp.v('ws'), n)); end $f$;
-- an order of one clear line, as the other server hears the answer to it
create or replace function pg_temp.asks(p_ref int, p_event int) returns jsonb language plpgsql as $f$ begin return pg_temp.place(p_ref, p_event, jsonb_build_array(pg_temp.line(p_ref, 'ONE'))); end $f$;
-- all that an order leaves here: its row, its draft, the message that is remembered, what is sent, what is in the history
create or replace function pg_temp.traces() returns text language sql volatile as $f$
  select concat_ws(' ', (select count(*) from public.remote_orders), (select count(*) from public.customer_orders), (select count(*) from public.business_inbox),
    (select count(*) from public.business_outbox), (select count(*) from public.events)) $f$;
create temp table answers (k text primary key, v jsonb);
do $do$
begin
  insert into public.members (id, workspace_id, status) values (pg_temp.u(13), pg_temp.v('ws')::uuid, 'customer');
  insert into public.billing_parties (member_id, workspace_id, first_name, last_name, country_code) values (pg_temp.u(13), pg_temp.v('ws')::uuid, 'Paul', 'Bernard', 'FR');
end $do$;

select is(public.setting_value(pg_temp.v('ws')::uuid, 'sales.open_orders_per_connection'), '200', 'two hundred unless somebody changes it');
select ok(pg_temp.limit_to(0) like 'ERR %', 'the number is one at least');
select ok(pg_temp.limit_to(10001) like 'ERR %', 'and ten thousand at most');
select ok(pg_temp.limit_to(2) not like 'ERR %', 'the business chooses two');

-- ── the number is reached ───────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.asks(100, 100) ->> 'outcome', 'applied', 'the first order comes in');
select is(pg_temp.asks(101, 101) ->> 'outcome', 'applied', 'and the second');
do $do$ begin perform pg_temp.keep('before', pg_temp.traces()); end $do$;
insert into answers values ('third', pg_temp.asks(102, 102));
select is((select v from answers where k = 'third'), '{"outcome": "order_refused", "answer": {"reason": "too_many_open"}}', 'the third is answered with its own reason, under a word every server knows');
select is(pg_temp.traces(), pg_temp.v('before'), 'and leaves nothing: no order, no draft, no message, nothing to read');
select is(pg_temp.asks(102, 102), (select v from answers where k = 'third'), 'the same message again hears the same while two wait');
select is(pg_temp.asks(101, 101) ->> 'outcome', 'duplicate', 'a message that was taken is answered as before');
select is(pg_temp.asks(101, 111) ->> 'outcome', 'applied', 'an order that is there is answered as before under another message too');
select is(pg_temp.stands(101), 'open draft', 'and nothing became of it');
select is(pg_temp.place(103, 103, '[]') ->> 'outcome', 'malformed', 'what is wrong with an order is said first');

-- ── room again ──────────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.confirmed(100), 'confirmed', 'the first one is confirmed, also at the number');
select is(pg_temp.asks(104, 104) ->> 'outcome', 'applied', 'the next one comes in');
select is(pg_temp.asks(105, 105) #>> '{answer,reason}', 'too_many_open', 'and the one after it waits');
select is(pg_temp.declined(101, 'Not now', 61), 'declined', 'one is declined, also at the number');
select is(pg_temp.asks(105, 106) ->> 'outcome', 'applied', 'which makes room');
select is(pg_temp.told('order.withdraw', 107, jsonb_build_object('order_ref', pg_temp.u(105))) ->> 'outcome', 'applied', 'one is taken back, also at the number');
select is(pg_temp.asks(106, 108) ->> 'outcome', 'applied', 'which makes room as well');

-- ── raised and lowered ──────────────────────────────────────────────────────────────────────────────────────────────
do $do$ begin perform pg_temp.limit_to(3); end $do$;
select is(pg_temp.asks(107, 109) ->> 'outcome', 'applied', 'a higher number lets one more in');
do $do$ begin perform pg_temp.limit_to(1); end $do$;
select is((select count(*) from public.remote_orders where state = 'open'), 3::bigint, 'a lower one takes nothing away');
select is(pg_temp.asks(108, 110) #>> '{answer,reason}', 'too_many_open', 'and lets nothing more in');
select is(pg_temp.confirmed(104) || ' ' || pg_temp.confirmed(106) || ' ' || (pg_temp.asks(108, 112) #>> '{answer,reason}'), 'confirmed confirmed too_many_open', 'until fewer wait than it says');

-- ── one connection alone ────────────────────────────────────────────────────────────────────────────────────────────
do $do$ begin perform pg_temp.keep('link', pg_temp.u(51)::text); perform pg_temp.linked(pg_temp.v('ws')::uuid, 'seller', pg_temp.u(13)); end $do$;
select is(pg_temp.asks(200, 200) ->> 'outcome', 'applied', 'another connection of the same business has a number of its own');
select is(pg_temp.asks(201, 201) #>> '{answer,reason}', 'too_many_open', 'which is reached by its own orders');
do $do$ begin delete from kept where k = 'link'; end $do$;
select is(pg_temp.asks(108, 113) #>> '{answer,reason}', 'too_many_open', 'and changes nothing for the first');

-- ── an order that has to be looked at counts as open until it is answered ───────────────────────────────────────────
-- the usual command for the draft of an order
create or replace function pg_temp.command(p_text text, p_ref int) returns text language plpgsql as $f$ begin return pg_temp.as_user(1, format(p_text, pg_temp.v('ws'), pg_temp.sale(p_ref))); end $f$;
-- a known order arrives with other terms: what the other server hears, and where the order stands
create or replace function pg_temp.differs(p_ref int, p_event int) returns text language plpgsql as $f$
begin return (pg_temp.place(p_ref, p_event, jsonb_build_array(pg_temp.line(p_ref, 'ONE', '{"quantity": "9"}'))) ->> 'outcome') || ' ' || pg_temp.stands(p_ref); end $f$;
do $do$ begin perform pg_temp.limit_to(2); end $do$;
select is(pg_temp.asks(109, 120) ->> 'outcome', 'applied', 'two wait again');
select is(pg_temp.differs(107, 121), 'terms_differ check terms_differ draft', 'one of them arrives with other terms: a person looks at it, and its draft stays');
select is(pg_temp.asks(110, 122) #>> '{answer,reason}', 'too_many_open', 'it keeps its place');
do $do$ begin perform pg_temp.as_user(1, format('select public.remote_order_seen_v1(%L)::text', (select id from public.remote_orders where order_ref = pg_temp.u(107)))); end $do$;
select is(pg_temp.asks(110, 123) #>> '{answer,reason}', 'too_many_open', 'also when somebody has seen it');
select ok(pg_temp.command('select public.confirm_customer_order_v1(%L, %L, 1, 1)::text', 107) not like 'ERR %', 'its draft is confirmed');
select is(pg_temp.asks(110, 124) ->> 'outcome', 'applied', 'and the next one comes in');
select is(pg_temp.differs(109, 125), 'terms_differ check terms_differ draft', 'the same with another one');
select is(pg_temp.asks(111, 126) #>> '{answer,reason}', 'too_many_open', 'which keeps its place too');
select ok(coalesce(pg_temp.command('select public.discard_customer_order_draft_v1(%L, %L)::text', 109), '') not like 'ERR %', 'its draft is removed');
select is(pg_temp.asks(111, 127) ->> 'outcome', 'applied', 'and the next one comes in as well');

-- ── switched off, and at rest ──────────────────────────────────────────────────────────────────────────────────────────
do $do$ begin update public.workspaces set feature_flags = feature_flags || '{"salesOrders": false}' where id = pg_temp.v('ws')::uuid; end $do$;
select is(pg_temp.asks(108, 114) ->> 'outcome', 'not_available', 'a business that takes no orders says that, whatever waits');
do $do$ begin
  update public.workspaces set feature_flags = feature_flags || '{"salesOrders": true}' where id = pg_temp.v('ws')::uuid;
  perform pg_temp.keep('before', pg_temp.traces());
  insert into public.businesses_at_rest (workspace_id, reason) values (pg_temp.v('ws')::uuid, 'other');
end $do$;
select is(pg_temp.asks(108, 115), '{"outcome": "at_rest"}', 'a business at rest asks for the message again later, whatever waits');
select is(pg_temp.traces(), pg_temp.v('before'), 'and keeps nothing of it');
select * from finish();
rollback;
