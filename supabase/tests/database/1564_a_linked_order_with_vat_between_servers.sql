-- SPDX-License-Identifier: AGPL-3.0-or-later
-- 1564: an order whose price has the VAT in it goes from one server to another. Beside the price before VAT, which every server reads, it says the
-- price as it was typed; the seller's draft has that price where its VAT rate is the same.
begin;
select plan(17);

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
  select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'vat-order-' || n || '@deskilo.test', '', now(), now(), now() from generate_series(1, 2) n;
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
  perform pg_temp.keep('ws', pg_temp.business('Seller 1564', 5)::text);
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


-- the buyer's own order, two at 170.00 with 20 % in it, as its server says it to another one
do $do$
declare v uuid; a text;
begin
  insert into public.suppliers (id, workspace_id, supplier_number, name, status) values (pg_temp.u(60), pg_temp.v('ws')::uuid, 'S1', 'Other', 'active');
  update public.workspaces set vat_regime = 'vat_registered', vat_id = 'FR40303265045', legal_id = '30326504500014' where id = pg_temp.v('ws')::uuid;
  update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.v('ws')::uuid;
  insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
  select pg_temp.u(71), pg_temp.v('ws')::uuid, 'Twenty', 20, 'S', not exists (select 1 from public.vat_rates r where r.workspace_id = pg_temp.v('ws')::uuid and r.is_default), true, '2000-01-01' where not exists (select 1 from public.vat_rates r where r.workspace_id = pg_temp.v('ws')::uuid and r.active and r.percent = 20);
  update public.services set vat_rate_id = (select r.id from public.vat_rates r where r.workspace_id = pg_temp.v('ws')::uuid and r.active and r.percent = 20 limit 1) where workspace_id = pg_temp.v('ws')::uuid;
  insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from) values (pg_temp.u(70), pg_temp.v('ws')::uuid, 'Seven', 7, 'S', false, true, '2000-01-01');
  update public.services set vat_rate_id = pg_temp.u(70) where id = pg_temp.u(22);
  a := pg_temp.as_user(1, format('select public.save_purchase_order_v1(%L, gen_random_uuid(), 0, %L)::text', pg_temp.v('ws'), jsonb_build_object('supplier_id', pg_temp.u(60), 'currency', 'EUR',
    'lines', '[{"description": "Line 1", "quantity": "2", "unit_price_cents": 17000, "price_gross": true, "vat_rate_percent": 20}]'::jsonb)));
  if a like 'ERR%' then raise exception 'setup: %', a; end if;
  v := (a::jsonb ->> 'id')::uuid;
  perform pg_temp.keep('terms', (select public.remote_order_terms(o)::text from public.purchase_orders o where o.id = v));
end $do$;
select is((select concat_ws(' ', x #>> '{lines,0,unit_price_cents}', x ->> 'net_cents', x #>> '{lines,0,vat_rate_percent}') from (select pg_temp.v('terms')::jsonb x) q), '14167 28333 20', 'the price and the amount before VAT, as every server reads them');
select is((select x #> '{lines,0,price_with_vat}' from (select pg_temp.v('terms')::jsonb x) q), '{"cents": 17000, "percent": "20"}', 'and the price as it was typed');
-- the lines of the draft an order made: quantity, price and what it is, amounts of the confirmed order
create or replace function pg_temp.draft(p_ref int) returns text language plpgsql as $f$ begin return (select string_agg(concat_ws(' ', e ->> 'quantity', e ->> 'unit_price', e ->> 'basis'), ', ' order by i)
  || coalesce(': ' || (r.frozen #>> '{lines,0,commercial,amounts,net_minor}') || ' ' || (r.frozen #>> '{lines,0,commercial,amounts,gross_minor}'), '')
  from public.customer_order_revisions r, jsonb_array_elements(r.lines) with ordinality x(e, i) where r.order_id = pg_temp.sale(p_ref) and r.superseded_at is null group by r.id); end $f$;
-- a line with the VAT in its price
create or replace function pg_temp.gross(p_code text, p_key text default '{"cents": 17000, "percent": "20"}', p_more jsonb default '{}') returns jsonb language sql as $f$
  select pg_temp.line(1, p_code, jsonb_build_object('unit_price_cents', 14167, 'price_with_vat', p_key::jsonb) || p_more) $f$;

select is(pg_temp.place(301, 1, jsonb_build_array(pg_temp.gross('ONE'))) ->> 'outcome', 'applied', 'an order with the price as typed is taken in');
select is(pg_temp.draft(301), '2 170 gross', 'and its draft has that price');
select is(pg_temp.confirmed(301), 'confirmed', 'it is confirmed as it was sent');
select is(pg_temp.draft(301), '2 170 gross: 28333 34000', 'and comes to 340.00');
select is(pg_temp.place(301, 2, jsonb_build_array(pg_temp.gross('ONE'))) ->> 'outcome', 'applied', 'the same order once more is answered the same');
select is(pg_temp.place(302, 3, jsonb_build_array(pg_temp.line(1, 'ONE', '{"unit_price_cents": 14167}'))) ->> 'outcome' || ' ' || pg_temp.draft(302) || ' ' || pg_temp.confirmed(302), 'applied 2 141.67 net confirmed', 'a server of before says the price before VAT, and that is what the order has');
select is(pg_temp.place(303, 4, jsonb_build_array(pg_temp.gross('HERS', '{"cents": 17000, "percent": "10"}', '{"unit_price_cents": 15455}'))) ->> 'outcome' || ' ' || pg_temp.draft(303) || ' ' || pg_temp.confirmed(303), 'applied 2 154.55 net confirmed', 'another rate than the seller''s: the price before VAT');
select is(pg_temp.place(304, 5, jsonb_build_array(pg_temp.gross('ONE', '{"cents": 100, "percent": "20"}'))) ->> 'outcome' || ' ' || pg_temp.draft(304), 'applied 2 141.67 net', 'a price with VAT that is not the price before VAT is not believed');
select is(pg_temp.place(305, 6, jsonb_build_array(pg_temp.gross('ONE', '{"cents": "x", "percent": []}'))) ->> 'outcome', 'malformed', 'nor one that is no price');
select is(pg_temp.place(306, 7, jsonb_build_array(pg_temp.gross('TWO'))) ->> 'outcome' || ' ' || pg_temp.draft(306), 'applied 2 170 gross', 'a line that names two items');
select is(pg_temp.chosen(306, 1, 'item', 22) || ' ' || pg_temp.draft(306), 'open 2 141.67 net', 'an item with another rate has the price before VAT');
select is(pg_temp.confirmed(306), 'confirmed', 'and is confirmed');
do $do$ begin perform pg_temp.place(307, 8, jsonb_build_array(pg_temp.gross('ONE')));
  update public.customer_order_revisions r set lines = jsonb_set(r.lines, '{0,vat_rate_id}', to_jsonb(pg_temp.u(70)::text)) where r.order_id = pg_temp.sale(307); end $do$;
select is(left(pg_temp.confirmed(307), 9), 'ERR DKR21', 'a draft with another rate under the price with VAT is not the order as it was sent');
do $do$ begin perform pg_temp.place(308, 9, jsonb_build_array(pg_temp.gross('ONE', '{"cents": 2, "percent": "7"}', '{"unit_price_cents": 2, "quantity": "1000"}'))); end $do$;
select is(pg_temp.draft(308) || ' ' || left(pg_temp.confirmed(308), 9), '1000 0.02 net ERR DKR21', 'over many pieces the price before VAT is another amount, and nobody confirms it by the way');
do $do$ begin update public.customer_order_revisions r set lines = jsonb_set(jsonb_set(r.lines, '{0,vat_rate_id}', to_jsonb(pg_temp.u(70)::text)), '{0,basis}', '"gross"') where r.order_id = pg_temp.sale(308); end $do$;
select is(pg_temp.confirmed(308), 'confirmed', 'with the rate and the price as they were sent it is confirmed');

select * from finish();
rollback;
