-- SPDX-License-Identifier: AGPL-3.0-or-later
-- An order from a customer on another server, seen from the supplier; the buyer's server is imitated. One draft for one order however
-- often it is told, the lines a person has to choose, the confirmation of exactly the terms, the refusal, the way back. Rolled back.
begin;
select plan(70);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8492-%s', lpad(n::text, 12, '0'))::uuid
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
-- the other server sends a message of kind p_kind under the event p_event, signed with the key of the link
create or replace function pg_temp.told(p_kind text, p_event int, p_content jsonb, p_key text default repeat('b', 64)) returns jsonb language plpgsql as $f$
declare
  v_body text := (p_content || jsonb_build_object('method', 'hmac-sha256-v1', 'kind', p_kind, 'link_id', pg_temp.u(50), 'generation', 1, 'sequence', p_event))::text;
  h jsonb;
begin
  h := jsonb_build_object('x-deskilo-protocol', '1', 'x-deskilo-purpose', 'business_link', 'x-deskilo-source', pg_temp.u(90), 'x-deskilo-target', public.installation_id(),
    'x-deskilo-event', pg_temp.u(p_event), 'x-deskilo-timestamp', floor(extract(epoch from now()))::bigint::text,
    'x-deskilo-digest', encode(extensions.digest(convert_to(v_body, 'UTF8'), 'sha256'), 'hex'), 'x-deskilo-key', 'link:' || pg_temp.u(50) || ':1:accepting-to-inviting');
  return public.business_inbox_accept('POST', '/business-inbox', h || jsonb_build_object('x-deskilo-signature', encode(extensions.hmac(
    convert_to(public.federation_signing_input('POST', '/business-inbox', 'business_link', pg_temp.u(90), public.installation_id(), pg_temp.u(p_event),
      (h ->> 'x-deskilo-timestamp')::bigint, h ->> 'x-deskilo-digest', h ->> 'x-deskilo-key'), 'UTF8'), convert_to(p_key, 'UTF8'), 'sha256'), 'hex')),
    encode(convert_to(v_body, 'UTF8'), 'base64'));
end $f$;
-- the next message of this server is handed over: its kind, or nothing
create or replace function pg_temp.taken() returns text language plpgsql as $f$
begin
  update public.business_outbox set next_attempt_at = now() where state = 'pending';
  perform pg_temp.keep('take', public.business_outbox_take(60)::text);
  return coalesce((pg_temp.v('take')::jsonb ->> 'body')::jsonb ->> 'kind', 'nothing');
end $f$;
-- the other server's answer to the message taken last; how the outgoing list books it
create or replace function pg_temp.settled(p_outcome text, p_answer jsonb default null) returns text language plpgsql as $f$ begin return (select public.business_outbox_settle((pg_temp.v('take')::jsonb ->> 'event_id')::uuid, (pg_temp.v('take')::jsonb ->> 'lease_token')::uuid,
    jsonb_strip_nulls(jsonb_build_object('outcome', p_outcome, 'answer', p_answer))) ->> 'state'); end $f$;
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
  values (pg_temp.u(50), p_ws, true, p_side, case p_side when 'buyer' then p_party end, case p_side when 'seller' then p_party end, 'active', 'https://b.example.org', pg_temp.u(90), pg_temp.u(91), 'Other GmbH',
    public.business_environment(p_ws), now(), now(), now(), 'link:' || pg_temp.u(50) || ':1:inviting-to-accepting', public.remote_link_secret_put(repeat('a', 64)), 'link:' || pg_temp.u(50) || ':1:accepting-to-inviting', public.remote_link_secret_put(repeat('b', 64)))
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
-- the row of an order, and the sales order it made
create or replace function pg_temp.row_of(p_ref int) returns public.remote_orders language sql as $f$ select o from public.remote_orders o where o.order_ref = pg_temp.u(p_ref) $f$;
create or replace function pg_temp.sale(p_ref int) returns uuid language plpgsql as $f$ begin return (select o.sales_order_id from public.remote_orders o where o.order_ref = pg_temp.u(p_ref)); end $f$;
create or replace function pg_temp.stands(p_ref int) returns text language plpgsql as $f$ begin return (select concat_ws(' ', o.state, o.reason, coalesce(s.status, 'none')) from public.remote_orders o left join public.customer_orders s on s.id = o.sales_order_id where o.order_ref = pg_temp.u(p_ref)); end $f$;
create or replace function pg_temp.confirmed(p_ref int, p_fingerprint text default null) returns text language plpgsql as $f$ begin return (select pg_temp.as_user(1, format('select public.remote_order_confirm_v1(%L, %L, %L) ->> ''state''', pg_temp.sale(p_ref),
    coalesce(p_fingerprint, (select o.fingerprint from public.remote_orders o where o.order_ref = pg_temp.u(p_ref))), gen_random_uuid()))); end $f$;
create or replace function pg_temp.declined(p_ref int, p_reason text, p_request int) returns text language plpgsql as $f$ begin return (select pg_temp.as_user(1, format('select public.remote_order_decline_v1(%L, %L, %L) ->> ''state''', pg_temp.sale(p_ref), p_reason, pg_temp.u(p_request)))); end $f$;
create or replace function pg_temp.chosen(p_ref int, n int, p_choice text, p_item int default null, p_variant int default null) returns text language plpgsql as $f$ begin return (select pg_temp.as_user(1, format('select public.remote_order_line_choose_v1(%L, %L, %L, %L, %L) ->> ''state''', pg_temp.sale(p_ref), pg_temp.u(n), p_choice, case when p_item is not null then pg_temp.u(p_item) end, case when p_variant is not null then pg_temp.u(p_variant) end))); end $f$;
-- the usual command for the draft
create or replace function pg_temp.command(p_text text, p_ref int) returns text language plpgsql as $f$ begin return (select pg_temp.as_user(1, format(p_text, pg_temp.v('ws'), pg_temp.sale(p_ref)))); end $f$;
do $do$
begin
  perform pg_temp.keep('ws', pg_temp.business('Seller 1494', 5)::text);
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

-- what makes nothing
select is(pg_temp.place(100, 1, '[]') ->> 'outcome', 'malformed', 'an order without lines');
select is(pg_temp.place(100, 1, jsonb_build_array(pg_temp.line(1, 'ONE', '{"quantity": "-1"}'))) ->> 'outcome', 'malformed', 'a quantity below nothing');
select is(pg_temp.place(100, 1, jsonb_build_array(pg_temp.line(1, 'ONE'), pg_temp.line(1, 'ONE'))) ->> 'outcome', 'malformed', 'one line twice');
select is(pg_temp.place(100, 1, jsonb_build_array(pg_temp.line(1, 'ONE')), '{}', '{"fingerprint": "x"}') ->> 'outcome', 'malformed', 'a fingerprint of other terms');
select is(pg_temp.place(100, 1, jsonb_build_array(pg_temp.line(1, 'ONE', '{"description": 7}'))) ->> 'outcome', 'malformed', 'a description that is no text');
select is(pg_temp.place(100, 1, jsonb_build_array(pg_temp.line(1, 'ONE')), '{"delivery": "Lyon"}') ->> 'outcome', 'malformed', 'an address that is no address');
select is(pg_temp.place(100, 1, jsonb_build_array(pg_temp.line(1, 'ONE')), '{"delivery": {"city": 7}}') ->> 'outcome', 'malformed', 'nor one with a part that is no text');
select is(pg_temp.place(100, 1, (select jsonb_agg(pg_temp.line(n, 'ONE')) from generate_series(1, 101) n)) ->> 'outcome', 'too_many_lines', 'more than a hundred lines');
select is(pg_temp.place(100, 1, jsonb_build_array(pg_temp.line(1, 'ONE')), '{"currency": "CHF"}'), '{"answer": {"currency": "EUR"}, "outcome": "currency_differs"}', 'another currency, with the one that is taken');
do $do$ begin update public.workspaces set feature_flags = feature_flags || '{"salesOrders": false}' where id = pg_temp.v('ws')::uuid; end $do$;
select is(pg_temp.place(100, 1, jsonb_build_array(pg_temp.line(1, 'ONE'))) ->> 'outcome', 'not_available', 'a business without sales orders');
do $do$ begin update public.workspaces set feature_flags = feature_flags || '{"salesOrders": true}' where id = pg_temp.v('ws')::uuid; end $do$;
select is(pg_temp.told('order.confirmed', 1, jsonb_build_object('order_ref', pg_temp.u(100))) ->> 'outcome', 'wrong_side', 'a customer confirms nothing');
select is((select count(*) from public.customer_orders) + (select count(*) from public.remote_orders), 0::bigint, 'nothing was made');

-- one order, one draft
select is(pg_temp.place(100, 1, jsonb_build_array(pg_temp.line(1, 'ONE'))), '{"answer": {"currency": "EUR"}, "outcome": "applied"}', 'an order arrives');
select is(pg_temp.place(100, 1, jsonb_build_array(pg_temp.line(1, 'ONE'))) ->> 'outcome', 'duplicate', 'the same message again');
select is(pg_temp.place(100, 2, jsonb_build_array(pg_temp.line(1, 'ONE'))) ->> 'outcome', 'applied', 'the same order in another message');
select is((select count(*) from public.customer_orders), 1::bigint, 'one draft');
select is(pg_temp.stands(100), 'open draft', 'it waits for the supplier');
select is((select concat_ws(' ', r.buyer_reference, r.lines #>> '{0,item_id}' = pg_temp.u(20)::text, r.lines #>> '{0,quantity}', r.lines #>> '{0,unit_price}') from public.customer_order_revisions r), 'BC-7 t 2 15', 'with the number, the item, the quantity and the price');
select is((select count(*) from public.remote_orders_waiting(pg_temp.u(50))), 1::bigint, 'among what waits');

-- the usual commands leave it alone
select is(pg_temp.command('select public.confirm_customer_order_v1(%L, %L, 1, 1)::text', 100), 'ERR DKR19 {"state": "open"}', 'the usual command does not confirm it');
select is(pg_temp.command('select public.discard_customer_order_draft_v1(%L, %L)::text', 100), 'ERR DKR19 {"state": "open"}', 'nor is it discarded');
select ok(pg_temp.as_user(2, format('select public.remote_order_confirm_v1(%L, ''x'', %L)::text', pg_temp.sale(100), pg_temp.u(60))) like 'ERR DKU04%', 'a stranger confirms nothing');
select is(pg_temp.confirmed(100, 'other'), 'ERR DKR21 {"problem": "fingerprint"}', 'only the terms that were read');
do $do$ begin update public.customer_order_revisions set lines = jsonb_set(lines, '{0,unit_price}', '"16"'); end $do$;
select is(pg_temp.confirmed(100), 'ERR DKR21 {"problem": "draft"}', 'a draft with another price is not confirmed');
do $do$ begin update public.customer_order_revisions set lines = jsonb_set(lines, '{0,unit_price}', '"15"'); end $do$;
select is(pg_temp.confirmed(100), 'confirmed', 'the order is confirmed');
select is(pg_temp.confirmed(100), 'confirmed', 'and once more the same');
select is(pg_temp.stands(100), 'confirmed confirmed', 'both read confirmed');
select is((select count(*) from public.business_outbox where kind = 'order.confirmed'), 1::bigint, 'one confirmation');
select is((select count(*) from public.invoices where workspace_id = pg_temp.v('ws')::uuid), 0::bigint, 'and no invoice');
select ok(pg_temp.command('select public.amend_customer_order_v1(%L, %L)::text', 100) like 'ERR DKR22%', 'a confirmed order is not changed');
select is(pg_temp.told('order.withdraw', 3, jsonb_build_object('order_ref', pg_temp.u(100))) ->> 'outcome', 'confirmed_already', 'the withdrawal comes too late');
select is(pg_temp.told('order.withdraw', 3, jsonb_build_object('order_ref', pg_temp.u(100))) #>> '{answer,fingerprint}', (pg_temp.row_of(100)).fingerprint, 'and says what was confirmed');
select is(pg_temp.taken() || ' ' || pg_temp.settled('no_answer') || ' ' || pg_temp.taken() || ' ' || pg_temp.settled('duplicate') || ' ' || pg_temp.stands(100), 'order.confirmed pending order.confirmed delivered confirmed confirmed', 'its answer is lost once');
select is(pg_temp.place(100, 4, jsonb_build_array(pg_temp.line(1, 'ONE', '{"quantity": "3"}'))) ->> 'outcome', 'terms_differ', 'the same order with other terms');
select is(pg_temp.stands(100), 'check terms_differ confirmed', 'a person is asked, and nothing changed');

-- lines that cannot be told
select is(pg_temp.place(101, 10, jsonb_build_array(pg_temp.line(1, 'SIZED'), pg_temp.line(2, 'NOBODY'), pg_temp.line(3, 'TWO'), pg_temp.line(4, 'ONE', '{"unit": {"code": "zzz", "label": "Zzz"}}'),
  pg_temp.line(5, null, '{"buyer_code": "HERS"}'), pg_temp.line(6, null, '{"buyer_code": "ONE"}'), pg_temp.line(7, null, '{"several_codes": true}'))) ->> 'outcome', 'applied', 'an order with lines nobody can tell');
select is((select string_agg(e #>> '{why}', ' ' order by e ->> 'id') from jsonb_array_elements((pg_temp.row_of(101)).lines) e),
  '["variant_missing"] ["no_item"] ["several_items"] ["unit_unknown"] [] ["no_item"] ["several_items"]', 'each says why; the customer''s own code is known, one that only looks like ours is not');
select is(pg_temp.confirmed(101), format('ERR DKR20 {"lines": ["%s", "%s", "%s", "%s", "%s", "%s"]}', pg_temp.u(1), pg_temp.u(2), pg_temp.u(3), pg_temp.u(4), pg_temp.u(6), pg_temp.u(7)), 'no confirmation while a line is open');
select is(pg_temp.chosen(101, 1, 'item', 21), 'ERR DKR23 {"problem": "variant_missing"}', 'an item with sizes needs one');
select is(pg_temp.chosen(101, 1, 'item', 20, 31), 'ERR DKR23 {"problem": "variant"}', 'of its own');
select is(pg_temp.chosen(101, 1, 'item', 99), 'ERR DKR23 {"problem": "item"}', 'an item of this business');
select is(pg_temp.chosen(101, 5, 'item', 20), 'ERR DKR23 {"problem": "line"}', 'a line that is told is not chosen again');
select is(pg_temp.chosen(101, 1, 'item', 21, 31) || pg_temp.chosen(101, 2, 'item', 22) || pg_temp.chosen(101, 3, 'item', 20) || pg_temp.chosen(101, 4, 'item', 20) || pg_temp.chosen(101, 6, 'item', 20) || pg_temp.chosen(101, 7, 'item', 20),
  'openopenopenopenopenopen', 'a person chooses');
select is((select r.lines #>> '{0,variant_id}' from public.customer_order_revisions r where r.order_id = pg_temp.sale(101)), pg_temp.u(31)::text, 'the draft follows');
do $do$ begin update public.customer_order_revisions r set lines = jsonb_set(r.lines, '{3,unit}', r.lines #> '{0,unit}') where r.order_id = pg_temp.sale(101); end $do$;
select is(pg_temp.confirmed(101) || ' ' || pg_temp.stands(101), 'confirmed confirmed confirmed', 'and is confirmed');
select is((select b.body::jsonb #> '{lines,0}' from public.business_outbox b where b.kind = 'order.confirmed' order by b.sequence desc limit 1), jsonb_build_object('id', pg_temp.u(1), 'choice', 'item', 'name', 'Item 21'), 'the buyer reads the choice in words, and no person');
select is(pg_temp.place(102, 11, jsonb_build_array(pg_temp.line(1, 'SIZED'))) ->> 'outcome' || ' ' || pg_temp.chosen(102, 1, 'as_written'), 'applied open', 'or a line is sold as it is written');
select is((select r.lines #>> '{0,item_id}' from public.customer_order_revisions r where r.order_id = pg_temp.sale(102)), null, 'without an item');

-- declining and taking back
select ok(pg_temp.declined(102, ' ', 70) like 'ERR DKU07%', 'who declines says why');
select is(pg_temp.declined(102, 'Sold out', 70) || ' ' || pg_temp.stands(102), 'declined declined none', 'declined, and the draft is gone');
select is(pg_temp.as_user(1, format('select public.remote_order_decline_v1(%L, ''Sold out'', %L) ->> ''replayed''', pg_temp.u(98), pg_temp.u(70))), 'true', 'the same request again');
select is(pg_temp.told('order.withdraw', 12, jsonb_build_object('order_ref', pg_temp.u(102))) #>> '{answer,reason}', 'Sold out', 'a withdrawal after that reads the reason');
select is(pg_temp.place(103, 13, jsonb_build_array(pg_temp.line(1, 'ONE'))) ->> 'outcome' || ' ' || (pg_temp.told('order.withdraw', 14, jsonb_build_object('order_ref', pg_temp.u(103))) ->> 'outcome') || ' ' || pg_temp.stands(103), 'applied applied withdrawn none', 'an open order is taken back');
select is(pg_temp.told('order.withdraw', 14, jsonb_build_object('order_ref', pg_temp.u(103))) ->> 'outcome', 'duplicate', 'and the same again');
select is(pg_temp.told('order.withdraw', 15, jsonb_build_object('order_ref', pg_temp.u(104))) ->> 'outcome' || ' ' || (pg_temp.place(104, 16, jsonb_build_array(pg_temp.line(1, 'ONE'))) ->> 'outcome') || ' ' || pg_temp.stands(104), 'applied applied withdrawn none', 'a withdrawal before its order: no draft');
select is(pg_temp.told('order.withdraw', 25, jsonb_build_object('order_ref', pg_temp.u(114))) ->> 'outcome' || ' ' || (pg_temp.place(114, 26, jsonb_build_array(pg_temp.line(1, 'ONE')), '{"delivery": 7}') ->> 'outcome') || ' ' || (pg_temp.row_of(114)).terms::text, 'applied applied {}', 'and of one taken back before it came nothing unchecked is kept');

-- the answer nobody knows, the pause, the end
select is(pg_temp.place(105, 17, jsonb_build_array(pg_temp.line(1, 'ONE'))) ->> 'outcome' || ' ' || pg_temp.confirmed(105), 'applied confirmed', 'one more');
do $do$ begin update public.business_outbox set state = 'cancelled' where kind = 'order.declined' or (kind = 'order.confirmed' and body::jsonb ->> 'order_ref' <> pg_temp.u(105)::text and state = 'pending'); end $do$;
select is(pg_temp.taken() || ' ' || pg_temp.settled('order_differs') || ' ' || pg_temp.stands(105), 'order.confirmed refused check order_differs confirmed', 'an answer that does not fit there is looked at here');
select is(pg_temp.place(106, 18, jsonb_build_array(pg_temp.line(1, 'ONE'))) ->> 'outcome' || ' ' || (pg_temp.place(107, 19, jsonb_build_array(pg_temp.line(1, 'ONE'))) ->> 'outcome'), 'applied applied', 'two more');
insert into public.remote_orders (id, workspace_id, link_id, order_ref, generation, side, state)
  select format('00000000-0000-0000-0000-%s', lpad(n::text, 12, '0'))::uuid, l.workspace_id, l.link_id, gen_random_uuid(), l.generation, 'seller', 'withdrawn'
    from public.remote_business_links l, generate_series(1, 101) n where l.link_id = pg_temp.u(50);
select is(pg_temp.as_user(1, format('select jsonb_array_length(l) || '' '' || jsonb_array_length(jsonb_path_query_array(l, ''$[*] ? (@.state == "open")'')) from public.remote_orders_v1(%L) l', pg_temp.v('ws'))), '100 2',
  'what waits is among the hundred, however many others there are');
do $do$ begin update public.remote_business_links set they_paused_at = now(); end $do$;
select is(pg_temp.confirmed(106) || ' ' || pg_temp.taken(), 'confirmed nothing', 'over a pause the answer waits');
do $do$ begin update public.remote_business_links set they_paused_at = null; end $do$;
select is(pg_temp.taken() || ' ' || pg_temp.settled('applied'), 'order.confirmed delivered', 'and goes when it is over');
-- the business rests: nothing is taken and nothing refused, so the other server brings the same message again
do $do$ begin perform set_config('deskilo.at_rest', '', true); insert into public.businesses_at_rest (workspace_id, reason) values (pg_temp.v('ws')::uuid, 'moving_away'); end $do$;
select is(pg_temp.place(190, 90, jsonb_build_array(pg_temp.line(1, 'ONE'))), '{"outcome": "at_rest"}'::jsonb, 'at rest: an answer that ends nothing');
select is((select count(*)::int from public.remote_orders where order_ref = pg_temp.u(190)) + (select count(*)::int from public.business_inbox where event_id = pg_temp.u(90)), 0, 'and nothing is kept');
do $do$ begin delete from public.businesses_at_rest; perform set_config('deskilo.at_rest', '', true); end $do$;
select is(pg_temp.place(190, 90, jsonb_build_array(pg_temp.line(1, 'ONE'))) ->> 'outcome' || ' ' || pg_temp.stands(190), 'applied open draft', 'awake: the same message makes the order');
select is(pg_temp.place(190, 90, jsonb_build_array(pg_temp.line(1, 'ONE'))) ->> 'outcome', 'duplicate', 'once');
do $do$ begin perform public.remote_link_end(pg_temp.u(50), false); end $do$;
select is(pg_temp.stands(107) || ', ' || pg_temp.stands(106), 'check link_ended draft, confirmed confirmed', 'the end: an open order is looked at, a confirmed one stays');
select ok(pg_temp.command('select public.discard_customer_order_draft_v1(%L, %L)::text', 107) like '%"discarded": true%', 'its draft is the supplier''s own now');
select ok(pg_temp.command('select public.cancel_customer_order_v1(%L, %L, ''why'')::text', 106) like '%cancelled%', 'a confirmed one can be cancelled');
select is(pg_temp.stands(106), 'check cancelled_here cancelled', 'with a word that the other side was not told');
select * from finish();
rollback;
