-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A supplier on another server takes no further order until some of the open ones are answered: what the buyer's side keeps of
-- that answer, that the draft can be sent again and is a new message then, and what a server that does not know the reason does
-- with it. The supplier's server is imitated. Rolled back.
begin;
select plan(13);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8534-%s', lpad(n::text, 12, '0'))::uuid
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
  perform pg_temp.keep('ws', pg_temp.business('Buyer 1533', 5)::text);
  insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u(11), pg_temp.v('ws')::uuid, 'S-1', 'Other GmbH');
  insert into public.services (id, workspace_id, name, price_cents, stockable, purchasable) values (pg_temp.u(20), pg_temp.v('ws')::uuid, 'Cloths', 9999, true, true);
  insert into public.item_codes (workspace_id, item_id, code, kind) values (pg_temp.v('ws')::uuid, pg_temp.u(20), 'OUR-1', 'own');
  insert into public.supplier_item_mappings (workspace_id, supplier_id, item_id, article_ref) values (pg_temp.v('ws')::uuid, pg_temp.u(11), pg_temp.u(20), 'THEIR-1');
  for n in 100 .. 103 loop perform pg_temp.order(n); end loop;
  perform pg_temp.linked(pg_temp.v('ws')::uuid, 'buyer', pg_temp.u(11));
end $do$;

-- the answer of a supplier who has enough open orders, as its server says it
create or replace function pg_temp.enough() returns text language sql as $f$ select pg_temp.settled('order_refused', '{"reason": "too_many_open"}') $f$;
-- the last message about order n
create or replace function pg_temp.message(n int) returns text language sql volatile as $f$
  select concat_ws(' ', b.state, b.outcome) from public.remote_orders o join public.business_outbox b on b.event_id = o.place_event_id where o.purchase_order_id = pg_temp.u(n) order by o.created_datetime desc, o.state = 'check' limit 1 $f$;

select is(pg_temp.sent(100, 200) || ' ' || pg_temp.taken() || ' ' || pg_temp.enough(), 'sending order.place refused', 'the answer is final for this message');
select is(pg_temp.stands(100), 'check too_many_open_orders draft', 'the order is a draft again, and why is kept as a reason of its own');
select is(pg_temp.message(100), 'refused too_many_open_orders', 'the list of messages says the same');
select is(pg_temp.taken(), 'nothing', 'nothing is sent again by itself');
select is((select attention from public.remote_business_links where link_id = pg_temp.u(50)), null, 'the connection needs no attention');

-- later, by hand
select is(pg_temp.sent(100, 201) || ' ' || pg_temp.taken() || ' ' || pg_temp.settled('applied', '{"currency": "EUR"}'), 'sending order.place delivered', 'the same order is sent again and taken');
select is((select count(distinct (order_ref, place_event_id)) from public.remote_orders where purchase_order_id = pg_temp.u(100)), 2::bigint, 'as a new order for the other side, in a new message');

-- another refusal, and a reason this version does not know
select is(pg_temp.sent(101, 202) || ' ' || pg_temp.taken() || ' ' || pg_temp.settled('order_refused') || ' ' || pg_temp.stands(101), 'sending order.place refused check order_refused draft', 'an order refused without a reason reads as before');
select is(pg_temp.sent(102, 203) || ' ' || pg_temp.taken() || ' ' || pg_temp.settled('order_refused', '{"reason": "something new"}') || ' ' || pg_temp.stands(102), 'sending order.place refused check order_refused draft', 'so does one with a reason nobody knows here');
select is(pg_temp.sent(103, 204) || ' ' || pg_temp.taken() || ' ' || pg_temp.settled('no_answer') || ' ' || pg_temp.back(103) || ' ' || pg_temp.taken() || ' ' || pg_temp.enough() || ' ' || pg_temp.stands(103) || ' ' || pg_temp.taken(),
  'sending order.place pending withdrawing order.place refused withdrawn draft nothing', 'one that is asked back meanwhile needs no withdrawal');

-- ── a server of an older version: this is its function, word for word ───────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.remote_order_settled(o business_outbox, p_outcome text, p_answer jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  r public.remote_orders;
  v_taken boolean := p_outcome in ('applied', 'duplicate', 'confirmed_already', 'declined_already');
begin
  if not v_taken and p_outcome not in ('malformed', 'unknown_method', 'other_business', 'bad_digest', 'event_conflict', 'unknown_kind', 'environment_differs', 'wrong_side',
      'not_available', 'currency_differs', 'too_many_lines', 'order_refused', 'terms_differ', 'unknown_order', 'order_differs') then
    return false;
  end if;
  update public.business_outbox set state = case when v_taken then 'delivered' else 'refused' end, outcome = p_outcome, settled_at = now(), lease_token = null, lease_until = null
   where event_id = o.event_id;
  update public.remote_business_links set attention = nullif(attention, 'undelivered') where link_id = o.link_id and v_taken;
  select * into r from public.remote_orders x where x.workspace_id = o.workspace_id and x.link_id = o.link_id and x.order_ref = (o.body::jsonb ->> 'order_ref')::uuid for update;
  if o.kind = 'order.place' then
    if p_answer ->> 'currency' ~ '^[A-Z]{3}$' then
      update public.remote_orders x set answer = coalesce(x.answer, '{}') || jsonb_build_object('currency', p_answer ->> 'currency') where x.id = r.id;
    end if;
    if v_taken then
      update public.remote_orders set state = 'received', acted_at = now() where id = r.id and state = 'sending';
    elsif p_outcome in ('terms_differ', 'event_conflict') then
      -- the other server has an order under this name: what it holds is not known here
      perform public.remote_order_check(r.id, p_outcome);
    elsif r.state = 'withdrawing' then
      -- there is nothing to take back
      update public.business_outbox x set state = 'cancelled', settled_at = now() where x.link_id = o.link_id and x.kind = 'order.withdraw' and x.state = 'pending'
         and x.body::jsonb ->> 'order_ref' = r.order_ref::text;
      update public.remote_orders set state = 'withdrawn', acted_at = now() where id = r.id;
      perform public.remote_order_reopen(r.id);
    elsif r.state = 'sending' then
      perform public.remote_order_check(r.id, p_outcome);
      perform public.remote_order_reopen(r.id);
    end if;
  elsif p_outcome in ('confirmed_already', 'declined_already') then
    perform public.remote_order_answer(r.id, split_part(p_outcome, '_', 1), p_answer ->> 'fingerprint', p_answer);
  elsif o.kind = 'order.withdraw' and v_taken then
    if r.state = 'withdrawing' then
      update public.remote_orders set state = 'withdrawn', acted_at = now() where id = r.id;
      perform public.remote_order_reopen(r.id);
    elsif r.state <> 'withdrawn' then
      perform public.remote_order_check(r.id, 'answer_does_not_fit');
    end if;
  elsif not v_taken then
    perform public.remote_order_check(r.id, p_outcome);
  end if;
  return true;
end;
$function$;
do $do$ begin perform pg_temp.order(110); end $do$;
select is(pg_temp.sent(110, 210) || ' ' || pg_temp.taken() || ' ' || pg_temp.enough(), 'sending order.place refused', 'it takes the answer as a refusal');
select is(pg_temp.stands(110), 'check order_refused draft', 'says the general words, and the order is a draft again');
select is(pg_temp.taken(), 'nothing', 'and sends nothing again by itself');
select * from finish();
rollback;
