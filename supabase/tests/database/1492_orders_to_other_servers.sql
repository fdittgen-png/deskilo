-- SPDX-License-Identifier: AGPL-3.0-or-later
-- An order to a supplier on another server, seen from the buyer; the supplier's server is imitated. What is sent and what never is,
-- every refusal, the answers in and out of order, the way back, the pause and the end of the link, new keys. Rolled back.
begin;
select plan(85);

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

-- a draft purchase order of p_lines lines
create or replace function pg_temp.order(n int, p_currency text default 'EUR', p_lines int default 1) returns void language sql as $f$
  insert into public.purchase_orders (id, workspace_id, year, number, supplier_id, currency, note, recipient_email, created_by_member_id)
  select pg_temp.u(n), m.workspace_id, 2026, n, pg_temp.u(11), p_currency, 'SECRET note', 'supplier@example.org', m.id from public.members m where m.workspace_id = pg_temp.v('ws')::uuid and m.user_id = pg_temp.u(1);
  insert into public.purchase_order_lines (id, workspace_id, order_id, line_no, service_id, description, quantity, unit, unit_price_cents, vat_rate_percent)
  select pg_temp.u(n * 1000 + i), pg_temp.v('ws')::uuid, pg_temp.u(n), i, pg_temp.u(20), 'Cloths', 2.50, '', 1200, 20 from generate_series(1, p_lines) i;
$f$;
-- person 1 sends, or takes back: the state, or the refusal
create or replace function pg_temp.sent(n int, p_request int) returns text language plpgsql as $f$ begin return (select pg_temp.as_user(1, format('select public.remote_order_send_v1(%L, %L) ->> ''state''', pg_temp.u(n), pg_temp.u(p_request)))); end $f$;
create or replace function pg_temp.back(n int) returns text language plpgsql as $f$ begin return (select pg_temp.as_user(1, format('select public.remote_order_withdraw_v1(%L) ->> ''state''', pg_temp.u(n)))); end $f$;
-- the last row of an order with the state of the order itself
create or replace function pg_temp.stands(n int) returns text language plpgsql as $f$ begin return (select concat_ws(' ', o.state, o.reason, p.state) from public.remote_orders o join public.purchase_orders p on p.id = o.purchase_order_id
   where p.id = pg_temp.u(n) order by o.state in ('declined', 'withdrawn'), o.created_datetime desc limit 1); end $f$;
-- what the supplier says of order n
create or replace function pg_temp.says(p_kind text, n int, p_event int, p_more jsonb default '{}') returns text language plpgsql as $f$ begin return (select pg_temp.told(p_kind, p_event, (select jsonb_build_object('order_ref', o.order_ref, 'fingerprint', o.fingerprint) from public.remote_orders o where o.purchase_order_id = pg_temp.u(n)
    order by o.state in ('declined', 'withdrawn') limit 1) || p_more) ->> 'outcome'); end $f$;
do $do$
begin
  perform pg_temp.keep('ws', pg_temp.business('Buyer 1492', 5)::text);
  insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u(11), pg_temp.v('ws')::uuid, 'S-1', 'Other GmbH');
  insert into public.services (id, workspace_id, name, price_cents, stockable, purchasable) values (pg_temp.u(20), pg_temp.v('ws')::uuid, 'Cloths', 9999, true, true);
  insert into public.item_codes (workspace_id, item_id, code, kind) values (pg_temp.v('ws')::uuid, pg_temp.u(20), 'OUR-1', 'own');
  insert into public.supplier_item_mappings (workspace_id, supplier_id, item_id, article_ref) values (pg_temp.v('ws')::uuid, pg_temp.u(11), pg_temp.u(20), 'THEIR-1');
  for n in 100 .. 114 loop perform pg_temp.order(n); end loop;
  perform pg_temp.order(120, 'CHF'), pg_temp.order(121, 'CHF'), pg_temp.order(122, 'EUR', 101), pg_temp.order(123, 'EUR', 100);
end $do$;

select is(pg_temp.sent(100, 200), 'ERR DKR12 {"state": null}', 'a supplier without a connection gets nothing this way');
do $do$ begin perform pg_temp.linked(pg_temp.v('ws')::uuid, 'buyer', pg_temp.u(11)); end $do$;
select ok(pg_temp.as_user(2, format('select public.remote_order_send_v1(%L, %L)::text', pg_temp.u(100), pg_temp.u(200))) like 'ERR DKU04%', 'a stranger sends nothing');
select is(pg_temp.sent(122, 200), 'ERR DKR18 {"max": 100, "problem": "lines"}', 'more than a hundred lines are refused');
select is((select state from public.purchase_orders where id = pg_temp.u(122)), 'draft', 'and the order stays a draft');
do $do$ begin update public.remote_business_links set peer_environment = case peer_environment when 'live' then 'test' else 'live' end; end $do$;
select ok(pg_temp.sent(100, 200) like 'ERR DKR09%', 'live and test exchange nothing');
do $do$ begin update public.remote_business_links set peer_environment = public.business_environment(workspace_id), they_paused_at = now(); end $do$;
select is(pg_temp.sent(100, 200), 'ERR DKR12 {"state": "paused_them"}', 'nothing new goes over a paused connection');
do $do$ begin update public.remote_business_links set they_paused_at = null; end $do$;

-- sending, and what is told
select is(pg_temp.sent(100, 200), 'sending', 'the order is sent');
select is(pg_temp.sent(100, 200), 'sending', 'the same request answers the same');
select is((select count(*) from public.business_outbox), 1::bigint, 'and there is one message');
select ok(pg_temp.sent(101, 200) like 'ERR DKU07%', 'the request belongs to that order');
select is(pg_temp.sent(100, 201), 'ERR DKR19 {"state": "sending"}', 'an order under way is not sent again');
select is((select concat_ws(' ', state, sent_via, document_number is not null) from public.purchase_orders where id = pg_temp.u(100)), 'sent linked t', 'the order is sent, with its number');
select is((select array_agg(k) from public.remote_orders o, jsonb_object_keys(o.terms) k where k <> all (array['reference', 'issued_on', 'wanted_on', 'currency', 'net_cents', 'lines', 'delivery'])), null, 'the order says no key but those allowed');
select is((select array_agg(k) from public.remote_orders o, jsonb_array_elements(o.terms -> 'lines') l, jsonb_object_keys(l) k
  where k <> all (array['id', 'description', 'quantity', 'unit', 'unit_price_cents', 'article_code', 'several_codes', 'buyer_code', 'vat_rate_percent'])), null, 'nor does a line');
select is((select array_agg(k) from public.remote_orders o, jsonb_object_keys(o.terms -> 'delivery') k where k <> all (array['name', 'street', 'postal_code', 'city', 'country'])), null, 'nor the address');
select ok((select body not like '%SECRET%' and body not like '%9999%' from public.business_outbox), 'no note and no price of the buyer''s own list');
select is((select (terms #> '{lines,0}') - 'id' from public.remote_orders), '{"quantity": "2.5", "buyer_code": "OUR-1", "description": "Cloths", "article_code": "THEIR-1", "unit_price_cents": 1200, "vat_rate_percent": "20"}', 'a line as it is told');
select is((select fingerprint from public.remote_orders), (select encode(sha256(convert_to(((body::jsonb) -> 'terms')::text, 'UTF8')), 'hex') from public.business_outbox), 'the fingerprint is that of the terms in the message');

-- no second way meanwhile
create or replace function pg_temp.command(p_name text, n int, p_more text default '') returns text language plpgsql as $f$ begin return (select pg_temp.as_user(1, format('select public.%s(%L, %L, %s%s, %L)::text', p_name, pg_temp.v('ws'), pg_temp.u(n), (select revision from public.purchase_orders where id = pg_temp.u(n)), p_more, gen_random_uuid()))); end $f$;
select is(pg_temp.command('begin_purchase_order_send_v1', 100), 'ERR DKR19 {"state": "sending"}', 'no e-mail while it is under way');
select is(pg_temp.command('mark_purchase_order_sent_v1', 100), 'ERR DKR19 {"state": "sending"}', 'nor on paper');
select is(pg_temp.command('cancel_purchase_order_v1', 100, ', ''why'''), 'ERR DKR19 {"state": "sending"}', 'it is taken back, not cancelled');

-- lost and repeated answers
select is(pg_temp.taken(), 'order.place', 'the message goes');
select is(pg_temp.settled('no_answer'), 'pending', 'its answer is lost');
select is(pg_temp.stands(100), 'sending sent', 'the buyer waits');
select is(pg_temp.taken() || ' ' || pg_temp.settled('duplicate', '{"currency": "EUR"}'), 'order.place delivered', 'it goes again and was there already');
select is(pg_temp.stands(100), 'received sent', 'received');
select is(pg_temp.says('order.confirmed', 100, 301, '{"lines": [{"id": "x", "choice": "item", "name": "Cloths M", "secret": 1}]}'), 'applied', 'the supplier confirms');
select is(pg_temp.says('order.confirmed', 100, 301, '{"lines": [{"id": "x", "choice": "item", "name": "Cloths M", "secret": 1}]}'), 'duplicate', 'the same message again');
select is(pg_temp.says('order.confirmed', 100, 302), 'applied', 'the same answer under another id');
select is(pg_temp.stands(100), 'confirmed sent', 'confirmed once');
select is((select answer from public.remote_orders where purchase_order_id = pg_temp.u(100)), '{"lines": [{"id": "x", "name": "Cloths M", "choice": "item"}], "currency": "EUR"}', 'the choice is kept in words, and only what is known here');
select is(pg_temp.command('begin_purchase_order_send_v1', 100), 'ERR DKR19 {"state": "confirmed"}', 'no e-mail of a confirmed order');
select is(pg_temp.back(100), 'ERR DKR22 {"state": "confirmed"}', 'a confirmed order is not taken back');
select is(pg_temp.says('order.declined', 100, 303, '{"reason": "no"}'), 'order_differs', 'a refusal after the confirmation does not fit');
select is(pg_temp.stands(100), 'check answer_does_not_fit sent', 'a person is asked, and the order stands');
select is((select count(*) from public.remote_orders_waiting(pg_temp.u(50))), 1::bigint, 'it waits');
select is(pg_temp.as_user(1, $q$select (x #>> '{other_servers,count}') from jsonb_array_elements(public.my_waiting_v1()) x where x ->> 'workspace_id' = pg_temp.v('ws')$q$), '1', 'among what waits for the person');
select ok(pg_temp.as_user(1, format('select public.remote_order_seen_v1(%L) ->> ''seen_at''', (select id from public.remote_orders where state = 'check'))) like '20%', 'somebody has looked');
select is((select count(*) from public.remote_orders_waiting(pg_temp.u(50))), 0::bigint, 'and it waits no longer');

-- an answer before the receipt is known, a wrong fingerprint, an unknown order, another key
select is(pg_temp.sent(101, 201) || ' ' || pg_temp.taken(), 'sending order.place', 'the second order goes');
select is(pg_temp.told('order.confirmed', 310, '{}', repeat('c', 64)) ->> 'outcome', 'unauthorized', 'another key is refused');
select is(pg_temp.told('order.confirmed', 311, jsonb_build_object('order_ref', pg_temp.u(99))) ->> 'outcome', 'unknown_order', 'an order nobody sent');
select is(pg_temp.told('order.place', 312, jsonb_build_object('order_ref', pg_temp.u(99))) ->> 'outcome', 'wrong_side', 'a supplier places no order');
select is(pg_temp.told('order.other', 313, '{}') ->> 'outcome', 'unknown_kind', 'a kind this server does not know');
select is(pg_temp.says('order.declined', 101, 314, '{"reason": "Sold out"}'), 'applied', 'the answer overtakes the receipt');
select is(pg_temp.settled('applied') || ' ' || pg_temp.stands(101), 'delivered declined draft', 'and is not undone by it: the order is a draft again');
select is((select answer ->> 'reason' from public.remote_orders where purchase_order_id = pg_temp.u(101)), 'Sold out', 'with the reason');
select is(pg_temp.sent(101, 202), 'sending', 'a declined order can go again');
select is(pg_temp.taken() || ' ' || pg_temp.settled('applied'), 'order.place delivered', 'and arrives');
select is(pg_temp.says('order.confirmed', 101, 315, '{"fingerprint": "other"}'), 'order_differs', 'other terms are not confirmed');
select is(pg_temp.stands(101), 'check terms_differ sent', 'a person compares');

-- taking back
select is(pg_temp.sent(102, 203) || ' ' || pg_temp.back(102) || ' ' || pg_temp.stands(102) || ' ' || pg_temp.taken(), 'sending withdrawn withdrawn draft nothing', 'a message that never left is back at once');
select is(pg_temp.back(102), 'withdrawn', 'and again the same');
select is(pg_temp.sent(103, 204) || ' ' || pg_temp.taken() || ' ' || pg_temp.settled('no_answer') || ' ' || pg_temp.back(103), 'sending order.place pending withdrawing', 'one that left is asked back');
select is(pg_temp.taken() || ' ' || pg_temp.settled('applied') || ' ' || pg_temp.stands(103), 'order.place delivered withdrawing sent', 'the order goes before its withdrawal');
select is(pg_temp.taken() || ' ' || pg_temp.settled('applied') || ' ' || pg_temp.stands(103), 'order.withdraw delivered withdrawn draft', 'the supplier let it go');
create or replace function pg_temp.crossing(n int, p_request int) returns text language plpgsql as $f$ begin return (select concat_ws(' ', pg_temp.sent(n, p_request), pg_temp.taken(), pg_temp.settled('applied'), pg_temp.back(n))); end $f$;
create or replace function pg_temp.already(n int) returns jsonb language plpgsql as $f$ begin return (select jsonb_build_object('fingerprint', fingerprint, 'lines', '[]'::jsonb, 'reason', 'No') from public.remote_orders where purchase_order_id = pg_temp.u(n)); end $f$;
select is(pg_temp.crossing(104, 205), 'sending order.place delivered withdrawing', 'a withdrawal goes out');
select is(pg_temp.says('order.confirmed', 104, 320) || ' ' || pg_temp.taken() || ' ' || pg_temp.settled('confirmed_already', pg_temp.already(104)) || ' ' || pg_temp.stands(104),
  'applied order.withdraw delivered confirmed sent', 'the confirmation came first, and arrives first');
select is(pg_temp.crossing(105, 206), 'sending order.place delivered withdrawing', 'another');
select is(pg_temp.taken() || ' ' || pg_temp.settled('confirmed_already', pg_temp.already(105)) || ' ' || pg_temp.says('order.confirmed', 105, 321) || ' ' || pg_temp.stands(105),
  'order.withdraw delivered applied confirmed sent', 'the confirmation came first, and arrives last');
select is(pg_temp.crossing(106, 207), 'sending order.place delivered withdrawing', 'and one that is declined meanwhile');
select is(pg_temp.taken() || ' ' || pg_temp.settled('declined_already', pg_temp.already(106)) || ' ' || pg_temp.stands(106), 'order.withdraw delivered declined draft', 'reads declined');

-- what the supplier's server refuses
select is(pg_temp.sent(121, 211), 'ERR DKR17 {"currency": "EUR"}', 'the next order in that currency does not leave');
do $do$ begin update public.remote_orders set answer = answer - 'currency'; end $do$;
select is(pg_temp.sent(120, 210) || ' ' || pg_temp.taken() || ' ' || pg_temp.settled('currency_differs', '{"currency": "EUR"}') || ' ' || pg_temp.stands(120), 'sending order.place refused check currency_differs draft', 'another currency: a person is asked, and the order can go another way');
select ok(pg_temp.command('mark_purchase_order_sent_v1', 120) like '%"sent"%', 'the refused one is sent on paper');
select is(pg_temp.sent(107, 212) || ' ' || pg_temp.taken() || ' ' || pg_temp.settled('terms_differ') || ' ' || pg_temp.stands(107), 'sending order.place refused check terms_differ sent', 'where the other side has something else, nothing is undone');
select is(pg_temp.sent(108, 213) || ' ' || pg_temp.taken() || ' ' || pg_temp.settled('no_answer') || ' ' || pg_temp.back(108) || ' ' || pg_temp.taken() || ' ' || pg_temp.settled('order_refused')
  || ' ' || pg_temp.stands(108) || ' ' || pg_temp.taken(), 'sending order.place pending withdrawing order.place refused withdrawn draft nothing', 'a refused order needs no withdrawal');
select is(pg_temp.sent(123, 214) || ' ' || pg_temp.taken() || ' ' || pg_temp.settled('applied'), 'sending order.place delivered', 'a hundred lines go');

-- new keys, pause and end with orders under way
select is(pg_temp.sent(109, 215) || ' ' || pg_temp.taken(), 'sending order.place', 'an order under way');
do $do$ begin
  perform pg_temp.keep('event', pg_temp.v('take')::jsonb ->> 'event_id'), pg_temp.keep('signature', pg_temp.v('take')::jsonb #>> '{headers,x-deskilo-signature}');
  update public.remote_business_links set generation = 2, out_secret_id = public.remote_link_secret_put(repeat('d', 64));
  perform public.business_outbox_recall(pg_temp.u(50));
end $do$;
select is(pg_temp.settled('applied'), 'lease_lost', 'an answer to the old keys counts no more');
select is(pg_temp.taken(), 'order.place', 'it goes again');
select ok(pg_temp.v('take')::jsonb ->> 'event_id' = pg_temp.v('event') and pg_temp.v('take')::jsonb #>> '{headers,x-deskilo-signature}' <> pg_temp.v('signature'), 'under its id, with the new key');
select is(pg_temp.settled('applied') || ' ' || pg_temp.stands(109), 'delivered received sent', 'and arrives');
select is(pg_temp.sent(110, 216) || ' ' || pg_temp.sent(111, 217) || ' ' || pg_temp.taken() || ' ' || pg_temp.settled('no_answer'), 'sending sending order.place pending', 'one was tried, one never left');
select is(pg_temp.as_user(1, format('select public.remote_link_set_state_v1(%L, ''paused'') ->> ''state''', pg_temp.u(50))) || ' ' || pg_temp.taken() || ' ' || pg_temp.settled('applied') || ' ' || pg_temp.taken(),
  'paused_us link.paused delivered nothing', 'the pause does not wait behind the orders, and they wait for its end');
select is(pg_temp.as_user(1, format('select public.remote_link_set_state_v1(%L, ''ended'') ->> ''state''', pg_temp.u(50))), 'ended', 'the connection ends');
select is(pg_temp.stands(109) || ', ' || pg_temp.stands(110) || ', ' || pg_temp.stands(111), 'check link_ended sent, check link_ended sent, check link_ended draft', 'open orders are looked at; the one that never left is a draft');
select is(pg_temp.stands(104), 'confirmed sent', 'a confirmed one stays confirmed');
select ok(pg_temp.command('cancel_purchase_order_v1', 104, ', ''why''') like '%"cancelled"%', 'and can be cancelled');
select is(pg_temp.stands(104), 'check cancelled_here cancelled', 'with a word that the other side was not told');
select is(pg_temp.told('order.confirmed', 330, '{}') ->> 'outcome', 'link_ended', 'nothing is taken any more');
select ok(pg_temp.as_user(1, format('select public.export_workspace_records(%L)::text', pg_temp.v('ws'))) like '%remote_orders%', 'the export of the business holds its orders');
select is(pg_temp.as_user(1, 'select count(*)::text from public.remote_orders'), 'ERR 42501 permission denied for table remote_orders', 'no client reads the table');
select ok(pg_temp.as_user(2, format('select public.remote_orders_v1(%L)::text', pg_temp.v('ws'))) like 'ERR DKN01%', 'nor a stranger the list');
select is(pg_temp.as_user(1, format('select jsonb_array_length(public.remote_orders_v1(%L, %L))::text', pg_temp.v('ws'), pg_temp.u(101))), '2', 'both ways of one order are read');
select * from finish();
rollback;
