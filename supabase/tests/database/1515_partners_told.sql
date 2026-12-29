-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The partners of a business that moved, one database playing both sides in turn. First the partner: a message that says where the other
-- business is now, forged, for another link, twice and wrong, then what waits until both agreed to new keys. Then the server that was
-- left: the one message it still sends, how it answers, when its keys go and what the owner reads. Rolled back.
begin;
select no_plan();

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8515-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create temp table kept (k text primary key, v text);
grant all on kept to public;
-- a value kept for later, and read again
create or replace function pg_temp.keep(p_k text, p_v text) returns void language sql as $f$
  insert into kept values (p_k, p_v) on conflict (k) do update set v = excluded.v
$f$;
create or replace function pg_temp.v(p_k text) returns text language sql stable as $f$ select v from kept where k = p_k $f$;
grant execute on function pg_temp.u(int), pg_temp.v(text) to authenticated;
-- a statement as person n, with the second factor unless p_aal says otherwise: its answer, or ERR, the code and the detail
create or replace function pg_temp.as_user(n int, p_sql text, p_aal text default 'aal2') returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', p_aal)::text, true);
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
-- the signature over the headers [h] with [p_key], as the other server makes and checks it
create or replace function pg_temp.sign(p_key text, h jsonb) returns text language sql as $f$
  select encode(extensions.hmac(convert_to(public.federation_signing_input('POST', '/business-inbox', h ->> 'x-deskilo-purpose',
    (h ->> 'x-deskilo-source')::uuid, (h ->> 'x-deskilo-target')::uuid, (h ->> 'x-deskilo-event')::uuid, (h ->> 'x-deskilo-timestamp')::bigint,
    h ->> 'x-deskilo-digest', h ->> 'x-deskilo-key'), 'UTF8'), convert_to(p_key, 'UTF8'), 'sha256'), 'hex')
$f$;
-- a message of the server p_source, signed with p_key under the name p_key_id
create or replace function pg_temp.peer(p_source uuid, p_key text, p_key_id text, p_event int, p_body jsonb) returns jsonb language plpgsql as $f$
declare h jsonb;
begin
  h := jsonb_build_object('x-deskilo-protocol', '1', 'x-deskilo-purpose', 'business_link', 'x-deskilo-source', p_source,
    'x-deskilo-target', public.installation_id(), 'x-deskilo-event', pg_temp.u(p_event),
    'x-deskilo-timestamp', floor(extract(epoch from now()))::bigint::text,
    'x-deskilo-digest', encode(extensions.digest(convert_to(p_body::text, 'UTF8'), 'sha256'), 'hex'), 'x-deskilo-key', p_key_id);
  return public.business_inbox_accept('POST', '/business-inbox', h || jsonb_build_object('x-deskilo-signature', pg_temp.sign(p_key, h)),
    encode(convert_to(p_body::text, 'UTF8'), 'base64'));
end $f$;
-- the name of a key of link n
create or replace function pg_temp.key_id(p_way text, n int) returns text language sql immutable as $f$ select concat_ws(':', 'link', pg_temp.u(n), 1, p_way) $f$;
-- the other business tells something about link p_link, signed with p_key
create or replace function pg_temp.told(p_link int, p_kind text, p_event int, p_sequence int, p_more jsonb default '{}', p_key text default 'fixture-in') returns text language sql as $f$
  select pg_temp.peer(pg_temp.u(90), p_key, pg_temp.key_id('in', p_link), p_event, p_more || jsonb_build_object('method', 'hmac-sha256-v1', 'kind', p_kind,
    'link_id', pg_temp.u(p_link), 'generation', 1, 'sequence', p_sequence)) ->> 'outcome'
$f$;
-- a link both agreed to, with its two keys in Vault
create or replace function pg_temp.link(n int, p_ws text, p_supplier int, p_name text) returns void language sql as $f$
  insert into public.trade_businesses (workspace_id) values (pg_temp.v(p_ws)::uuid) on conflict do nothing;
  insert into public.remote_business_links (link_id, workspace_id, inviting, side, supplier_id, state, peer_origin, peer_trade_business_id, peer_installation_id, peer_name,
      peer_country, peer_environment, keys_since, out_key_id, out_secret_id, in_key_id, in_secret_id, agreed_at, active_at)
  values (pg_temp.u(n), pg_temp.v(p_ws)::uuid, true, 'buyer', pg_temp.u(p_supplier), 'active', 'https://b.example.org', pg_temp.u(91), pg_temp.u(90), p_name,
      'DE', 'test', now(), pg_temp.key_id('out', n), public.remote_link_secret_put('fixture-out'), pg_temp.key_id('in', n), public.remote_link_secret_put('fixture-in'), now(), now())
$f$;
-- a column of a link as text
create or replace function pg_temp.l(n int, p_column text) returns text language sql as $f$
  select to_jsonb(l) ->> p_column from public.remote_business_links l where l.link_id = pg_temp.u(n)
$f$;
-- what stays as it is when the other side only says something: address, keys and state
create or replace function pg_temp.kept_as_is(n int) returns text language sql as $f$
  select concat_ws(' ', l.peer_origin, l.state, l.generation, l.out_secret_id, l.in_secret_id, l.peer_installation_id) from public.remote_business_links l where l.link_id = pg_temp.u(n)
$f$;
-- takes the next message that is due and keeps it
create or replace function pg_temp.take() returns jsonb language plpgsql as $f$
begin
  perform pg_temp.keep('take', public.business_outbox_take(60)::text);
  return pg_temp.v('take')::jsonb;
end $f$;
-- the answer to the message taken last
create or replace function pg_temp.settled(p_result jsonb) returns text language sql as $f$
  select public.business_outbox_settle((pg_temp.v('take')::jsonb ->> 'event_id')::uuid, (pg_temp.v('take')::jsonb ->> 'lease_token')::uuid, p_result) ->> 'state'
$f$;

do $do$
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'told-' || n || '@test.example', '', now(), now(), now()
    from generate_series(1, 3) n;
  insert into public.platform_admins (user_id) values (pg_temp.u(1));
  delete from public.push_config;
  insert into public.push_config (id, functions_url, anon_key) values (true, 'https://a.example.org/functions/v1', 'anon');
  perform pg_temp.as_user(1, format('select public.create_workspace_once(%L, ''Partner shop'', ''FR'', ''EUR'', ''Europe/Paris'', ''dev'', false, ''{}'')::text', pg_temp.u(5)));
  perform pg_temp.as_user(2, format('select public.create_workspace_once(%L, ''Go shop'', ''FR'', ''EUR'', ''Europe/Paris'', ''dev'', false, ''{}'')::text', pg_temp.u(6)));
  perform pg_temp.keep('partner', (select id::text from public.workspaces where name = 'Partner shop')), pg_temp.keep('go', (select id::text from public.workspaces where name = 'Go shop'));
  update public.workspaces set feature_flags = feature_flags || (select jsonb_object_agg(feature_key, true) from public.feature_registry_entries where countries is null)
   where id::text in (pg_temp.v('partner'), pg_temp.v('go'));
  insert into public.suppliers (id, workspace_id, supplier_number, name) select pg_temp.u(10 + n), pg_temp.v('partner')::uuid, 'S-' || n, 'Supplier ' || n from generate_series(1, 2) n;
  insert into public.suppliers (id, workspace_id, supplier_number, name) select pg_temp.u(20 + n), pg_temp.v('go')::uuid, 'S-' || n, 'Supplier ' || n from generate_series(1, 4) n;
  insert into public.members (workspace_id, user_id, status) values (pg_temp.v('go')::uuid, pg_temp.u(3), 'active');
end $do$;
select isnt(pg_temp.as_user(1, $q$select public.instance_linked_servers_set_v1(array['https://b.example.org', 'https://c.example.org'])::text$q$) like 'ERR%', true, 'the operator names the servers');
select pg_temp.link(31, 'partner', 11, 'Bean Partner'), pg_temp.link(32, 'partner', 12, 'Other Partner');

-- ── the partner hears it ──
select pg_temp.keep('before', pg_temp.kept_as_is(31));
select is(pg_temp.told(31, 'link.moved', 101, 1, '{"address": "https://c.example.org"}', 'fixture-wrong'), 'unauthorized', 'a wrong signature says nothing');
select is(pg_temp.peer(pg_temp.u(90), 'fixture-in', pg_temp.key_id('in', 31), 102, jsonb_build_object('method', 'hmac-sha256-v1', 'kind', 'link.moved', 'link_id', pg_temp.u(32),
  'generation', 1, 'sequence', 1, 'address', 'https://c.example.org')) ->> 'outcome', 'malformed', 'the keys of one link do not speak for another');
select is(pg_temp.l(31, 'moved_to') is null and pg_temp.l(32, 'moved_to') is null, true, 'neither left a sentence');
select is(pg_temp.told(31, 'link.moved', 103, 1, '{"address": "http://c.example.org"}'), 'malformed', 'what is no address of a server is refused');
select is(pg_temp.told(31, 'link.moved', 104, 1), 'malformed', 'so is a message without one');
select is(pg_temp.told(31, 'link.moved', 105, 1, '{"address": "https://b.example.org"}'), 'malformed', 'and the address it has already');
select is(pg_temp.told(31, 'link.gone', 106, 1, '{"address": "https://c.example.org"}'), 'unknown_kind', 'another word is refused as before');
insert into public.business_outbox (event_id, workspace_id, link_id, generation, kind, sequence, body)
values (pg_temp.u(60), pg_temp.v('partner')::uuid, pg_temp.u(31), 1, 'order.withdraw', 1, '{"kind": "order.withdraw"}');
update public.remote_business_links set sequence_out = 1 where link_id = pg_temp.u(31);
select is(pg_temp.told(31, 'link.moved', 107, 1, '{"address": "https://d.example.org"}'), 'applied', 'the message is taken');
select is(pg_temp.told(31, 'link.moved', 107, 1, '{"address": "https://d.example.org"}'), 'duplicate', 'and once only');
select is(pg_temp.told(31, 'link.moved', 108, 2, '{"address": "https://c.example.org"}'), 'applied', 'a second move before anybody agreed');
select is(pg_temp.told(31, 'link.moved', 109, 1, '{"address": "https://d.example.org"}'), 'superseded', 'the older one comes too late');
select is(pg_temp.l(31, 'moved_to'), 'https://c.example.org', 'the newer address stands, the older sentence is gone');
select is(pg_temp.kept_as_is(31), pg_temp.v('before'), 'address, keys and state of the link are as they were');
select is(pg_temp.l(32, 'moved_to'), null, 'the other link says nothing');
select is((select concat_ws(' ', x ->> 'moved_to', x ->> 'server', x ->> 'needs_invitation') from jsonb_array_elements(pg_temp.as_user(1, $q$select (public.remote_links_v1(pg_temp.v('partner')::uuid) -> 'links')::text$q$)::jsonb) x
            where x ->> 'link_id' = pg_temp.u(31)::text), 'https://c.example.org https://b.example.org false', 'the page of the link reads both addresses');
select is(pg_temp.as_user(1, $q$select jsonb_path_query_first(public.my_waiting_v1(), '$[*].other_servers.count')::text$q$), '1', 'it needs somebody, once');
select is(pg_temp.take(), null, 'nothing is sent, neither to the new address nor to the old one');
update public.business_outbox set created_datetime = now() - interval '40 days' where event_id = pg_temp.u(60);
select is(pg_temp.take(), null, 'nor after forty days');
select is((select concat_ws(' ', state, attempts) from public.business_outbox where event_id = pg_temp.u(60)), 'pending 0', 'and the order is not lost');
select is(pg_temp.told(31, 'link.resumed', 110, 3), 'applied', 'the business is back and goes on');
select is(pg_temp.l(31, 'moved_to'), null, 'the sentence is gone with it');
select is(pg_temp.told(31, 'link.moved', 111, 4, '{"address": "https://c.example.org"}'), 'applied', 'it moves after all');

-- the answer of the old server says it as well
insert into public.business_outbox (event_id, workspace_id, link_id, generation, kind, sequence, body)
values (pg_temp.u(61), pg_temp.v('partner')::uuid, pg_temp.u(32), 1, 'order.withdraw', 1, '{"kind": "order.withdraw"}');
select is(pg_temp.take() ->> 'event_id', pg_temp.u(61)::text, 'a message to the other link leaves');
select is(pg_temp.settled('{"outcome": "moved", "answer": {"address": "https://c.example.org"}}'), 'pending', 'answered "moved" it waits');
select is(pg_temp.l(32, 'moved_to'), 'https://c.example.org', 'and the sentence stands at once');
select is(pg_temp.told(32, 'link.paused', 112, 1), 'applied', 'that one only paused');
select is(pg_temp.l(32, 'moved_to'), null, 'so it is not away');
update public.business_outbox set next_attempt_at = now() where event_id = pg_temp.u(61);
select is(pg_temp.told(32, 'link.resumed', 113, 2), 'applied', 'it goes on');
select is(pg_temp.take() ->> 'event_id', pg_temp.u(61)::text, 'and the message leaves again');
select is(pg_temp.settled('{"outcome": "moved", "answer": {"address": "javascript:alert(1)"}}'), 'pending', 'an answer without an address');
select is(pg_temp.l(32, 'moved_to'), null, 'is no sentence');

-- the new invitation: until the other side has agreed nothing leaves but the claim
select pg_temp.keep('ticket', repeat('ab', 32));
select is(pg_temp.as_user(1, format('select public.remote_link_accept_v1(%L, %L, ''buyer'', %L, %L) ->> ''state''', pg_temp.v('partner'),
  format('deskilo://connect?server=c.example.org&link=%s#%s', pg_temp.u(31), pg_temp.v('ticket')), pg_temp.u(11), pg_temp.u(71))), 'active', 'the partner opens the new invitation');
select is(pg_temp.as_user(1, $q$select jsonb_path_query_first(public.my_waiting_v1(), '$[*].other_servers.count')::text$q$), '0', 'nothing is left to do here');
select is(pg_temp.take() ->> 'origin', 'https://c.example.org', 'the claim goes to the server of the invitation');
select is(pg_temp.settled('{"outcome": "moved", "answer": {"address": "https://d.example.org"}}'), 'pending', 'that server says "moved": the claim waits as with a server that rests');
select is(pg_temp.l(31, 'moved_to'), 'https://c.example.org', 'and only the address both agreed on speaks of the link: the sentence is as it was');
update public.business_outbox set next_attempt_at = now() where link_id = pg_temp.u(31) and kind = 'link.claim';
select is(pg_temp.take() ->> 'origin', 'https://c.example.org', 'the claim is tried again');
select is(pg_temp.settled(jsonb_build_object('outcome', 'applied', 'answer', jsonb_build_object('nonce', repeat('cd', 32), 'generation', 2, 'side', 'seller', 'card',
  jsonb_build_object('name', 'Bean Partner', 'country', 'DE', 'environment', 'test', 'origin', 'https://c.example.org', 'installation_id', pg_temp.u(92), 'trade_business_id', pg_temp.u(91))))),
  'delivered', 'and is answered');
select is(pg_temp.take(), null, 'the order still waits');
select is(pg_temp.l(31, 'moved_to'), 'https://c.example.org', 'and so does the sentence');
select pg_temp.keep('next', (select jsonb_build_object('in', i.decrypted_secret, 'in_id', h.in_key_id, 'out', o.decrypted_secret, 'out_id', h.out_key_id)::text from public.remote_link_handshakes h
  join vault.decrypted_secrets i on i.id = h.in_secret_id join vault.decrypted_secrets o on o.id = h.out_secret_id where h.link_id = pg_temp.u(31)));
select is(pg_temp.peer(pg_temp.u(92), pg_temp.v('next')::jsonb ->> 'in', pg_temp.v('next')::jsonb ->> 'in_id', 120, jsonb_build_object('method', 'hmac-sha256-v1', 'kind', 'link.agreed',
  'link_id', pg_temp.u(31), 'generation', 2, 'sequence', 1)) ->> 'outcome', 'applied', 'the business agreed on its new server');
select is(concat_ws(' ', pg_temp.l(31, 'peer_origin'), pg_temp.l(31, 'moved_to')), 'https://c.example.org', 'the link has the new address and the sentence is gone');
select is((select concat_ws(' ', t ->> 'event_id', t ->> 'origin', t #>> '{headers,x-deskilo-signature}' = pg_temp.sign(pg_temp.v('next')::jsonb ->> 'out', t -> 'headers'),
             t #>> '{headers,x-deskilo-key}' = pg_temp.v('next')::jsonb ->> 'out_id') from (select pg_temp.take() as t) x),
          pg_temp.u(60) || ' https://c.example.org t t', 'the order that waited leaves by itself, under its id, signed anew');
select is(pg_temp.take(), null, 'and once');
select is(pg_temp.told(31, 'link.paused', 121, 9), 'unauthorized', 'the keys of before open nothing any more');

-- ── the server that was left ──
select pg_temp.link(41, 'go', 21, 'Ada'), pg_temp.link(42, 'go', 22, 'Bob'), pg_temp.link(43, 'go', 23, 'Cem'), pg_temp.link(44, 'go', 24, 'Dan');
-- one nobody can be told over any more, and one that never got further than an invitation
update public.remote_business_links set out_secret_id = null where link_id = pg_temp.u(44);
insert into public.businesses_at_rest (workspace_id, reason) values (pg_temp.v('go')::uuid, 'moving_away');
insert into public.business_departures (id, business_id, business_name, place_id, to_server, to_address, to_label, to_country, to_key, hand_back_print, release, rest_state, copy_print, copy_rows, copy_files)
values (pg_temp.u(50), pg_temp.v('go')::uuid, 'Go shop', pg_temp.u(51), pg_temp.u(93), 'https://new.example.org', 'New house', 'DE', 'fixture-public', public.business_move_print('fixture-way-back'),
  'fixture-release', public.business_move_rest_state(array[pg_temp.v('go')::uuid]), repeat('0', 64), 1, 0);
select set_config('deskilo.at_rest', '', true);
select pg_temp.keep('pass', pg_temp.as_user(1, 'select public.operator_move_pass_v1() ->> ''pass'''));
select is(pg_temp.told(41, 'link.paused', 130, 1), 'at_rest', 'before the release the server says it rests');
select is(pg_temp.take(), null, 'and sends nothing');
savepoint before_release;
create or replace function pg_temp.lets_go() returns text language sql as $f$
  select public.business_move_let_go(pg_temp.v('pass'), jsonb_build_object('format', 1, 'place', pg_temp.u(51), 'business', pg_temp.v('go'), 'server', pg_temp.u(93), 'copy', repeat('0', 64),
    'release', public.business_move_print('fixture-release'), 'rows', 1, 'files', 0)) ->> 'again'
$f$;
select is(pg_temp.lets_go(), 'false', 'the server lets go');
select is(pg_temp.lets_go(), 'true', 'asked again nothing happens twice');
select is((select string_agg(concat_ws(' ', kind, link_id = any (array[pg_temp.u(41), pg_temp.u(42), pg_temp.u(43)]), body::jsonb ->> 'address'), ', ') from public.business_outbox where workspace_id = pg_temp.v('go')::uuid),
  'link.moved t https://new.example.org, link.moved t https://new.example.org, link.moved t https://new.example.org', 'one message for each link with keys');
select is(pg_temp.peer(pg_temp.u(90), 'fixture-in', pg_temp.key_id('in', 41), 131, jsonb_build_object('method', 'hmac-sha256-v1', 'kind', 'link.paused', 'link_id', pg_temp.u(41), 'generation', 1, 'sequence', 1)),
  '{"outcome": "moved", "answer": {"address": "https://new.example.org"}}', 'a later message is answered with the address');
select is(pg_temp.told(41, 'link.paused', 132, 1, '{}', 'fixture-wrong'), 'unauthorized', 'only who holds the keys hears it');
select is((select count(*)::int from public.business_inbox where workspace_id = pg_temp.v('go')::uuid), 0, 'and nothing of it is kept');
select throws_ok($q$select public.business_outbox_put(pg_temp.u(41), 'link.resumed')$q$, 'DKR24', null, 'nothing else can be written for the business');
-- another message put there past the guard does not leave
select set_config('deskilo.rest_lets', pg_temp.v('go'), true);
insert into public.business_outbox (event_id, workspace_id, link_id, generation, kind, sequence, body, next_attempt_at) values
  (pg_temp.u(62), pg_temp.v('go')::uuid, pg_temp.u(44), 1, 'link.ended', 50, '{}', now() - interval '1 day'), (pg_temp.u(63), pg_temp.v('go')::uuid, pg_temp.u(41), 1, 'order.withdraw', 51, '{}', now() - interval '1 day');
select set_config('deskilo.rest_lets', '', true);
select matches(public.business_outbox_tick(), '^(posted|not_configured)$', 'the schedule sees the news');
select pg_temp.keep('first', pg_temp.take()::text);
select is(pg_temp.v('first')::jsonb ->> 'origin', 'https://b.example.org', 'it goes to the address the link has');
select is((pg_temp.v('first')::jsonb ->> 'body')::jsonb ->> 'kind', 'link.moved', 'and is the news');
select is(pg_temp.settled('{"outcome": "applied"}'), 'delivered', 'the partner took it');
select is((select count(*)::int from public.remote_business_links l where l.workspace_id = pg_temp.v('go')::uuid and l.in_secret_id is null), 1, 'the keys of that link go at once');
select pg_temp.take();
select is(pg_temp.settled('{"outcome": "unknown_kind"}'), 'refused', 'a server of before does not know the message');
select pg_temp.take();
select is(pg_temp.settled('{"outcome": "no_answer"}'), 'pending', 'a silent one is tried again');
select is(pg_temp.take(), null, 'nothing else leaves while the business rests');
select is(pg_temp.as_user(3, $q$select public.business_partners_v1(pg_temp.v('go')::uuid)::text$q$) like 'ERR DKN01%', true, 'a member does not read who was told');
select is((select string_agg(x ->> 'state', ' ' order by x ->> 'state') from jsonb_array_elements(pg_temp.as_user(2, $q$select (public.business_partners_v1(pg_temp.v('go')::uuid) -> 'partners')::text$q$, 'aal1')::jsonb) x),
  'not_reached not_reached on_its_way told', 'the owner reads whom the server told and whom not');
select public.remote_link_secrets_purge();
select is((select count(*)::int from public.remote_business_links l where l.workspace_id = pg_temp.v('go')::uuid and l.in_secret_id is not null), 3, 'the other keys stay for now');
update public.business_departures set released_at = now() - interval '15 days' where id = pg_temp.u(50);
savepoint before_night;
select public.remote_link_secrets_purge();
select is((select count(*)::int from public.remote_business_links l where l.workspace_id = pg_temp.v('go')::uuid and coalesce(l.in_secret_id, l.out_secret_id) is not null), 0, 'after the last day of trying no key is left');
select is((select count(*)::int from public.business_outbox where kind = 'link.moved' and state in ('pending', 'sending')), 0, 'and nothing is tried any more');
select is(pg_temp.told(41, 'link.paused', 133, 1), 'unauthorized', 'so later messages open nothing');
rollback to savepoint before_night;
select is(public.business_move_wake(pg_temp.v('pass'), pg_temp.v('go')::uuid, pg_temp.u(51), 'fixture-way-back') ->> 'again', 'false', 'the business is handed back');
select is((select count(*)::int from public.business_outbox where kind = 'link.moved' and state in ('pending', 'sending')), 0, 'what was not told is not told');
select is((select count(*)::int from public.business_outbox where workspace_id = pg_temp.v('go')::uuid and kind = 'link.resumed'), 2, 'who can be reached hears that the link goes on');
select is((select count(*)::int from jsonb_array_elements(pg_temp.as_user(2, $q$select (public.remote_links_v1(pg_temp.v('go')::uuid) -> 'links')::text$q$)::jsonb) x where (x ->> 'needs_invitation')::boolean), 2,
  'the links without keys ask for a new invitation');
select is(pg_temp.as_user(2, $q$select jsonb_path_query_first(public.my_waiting_v1(), '$[*].other_servers.count')::text$q$), '2', 'and stand under what needs the owner');
select is(pg_temp.as_user(2, format('select public.remote_link_agree_v1(%L, null)::text', pg_temp.u(44))) like '{%"replayed": true%', true, 'nobody agrees to a link nobody answered');
select is(pg_temp.as_user(2, format('select (public.remote_link_renew_v1(%L, %L) ->> ''link_text'') like ''deskilo://connect?%%''', pg_temp.u(44), pg_temp.u(72))), 'true', 'its owner makes the invitation');
select is(pg_temp.as_user(2, $q$select jsonb_path_query_first(public.my_waiting_v1(), '$[*].other_servers.count')::text$q$), '1', 'and that link needs nobody any more');
-- as the copy leaves it on the new server: agreed once, and waiting for this side
set local session_replication_role = replica;
update public.remote_business_links set state = 'waiting_us' where link_id = pg_temp.u(41);
set local session_replication_role = origin;
select is(pg_temp.as_user(2, $q$select jsonb_path_query_first(public.my_waiting_v1(), '$[*].other_servers.count')::text$q$), '1', 'a link that came with a move is counted once');
select is(pg_temp.as_user(2, format('select public.remote_link_agree_v1(%L, null)::text', pg_temp.u(41))) like 'ERR DKR14%', true, 'and cannot be agreed to before the other side answered');


-- a business of two rooms: who owns only the room for trying things reads nothing of the live one
select isnt(pg_temp.as_user(2, format('select public.create_workspace_once(%L, ''Two rooms'', ''FR'', ''EUR'', ''Europe/Paris'', ''dev'', true, ''{"environmentPairs": true}'')::text', pg_temp.u(7))) like 'ERR%', true, 'a business with two rooms');
select pg_temp.keep('live', (select id::text from public.workspaces where name = 'Two rooms' order by (environment = 'dev') limit 1)),
       pg_temp.keep('trying', (select id::text from public.workspaces where name = 'Two rooms' order by (environment = 'dev') desc limit 1));
insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u(25), pg_temp.v('live')::uuid, 'S-1', 'Supplier');
select pg_temp.link(45, 'live', 25, 'Eva');
update public.remote_business_links set out_secret_id = null where link_id = pg_temp.u(45);
insert into public.members (workspace_id, user_id, status) values (pg_temp.v('trying')::uuid, pg_temp.u(3), 'active');
set local session_replication_role = replica;
update public.members set is_owner = true where workspace_id = pg_temp.v('trying')::uuid and user_id = pg_temp.u(3);
set local session_replication_role = origin;
create or replace function pg_temp.partners(n int, p_ws text) returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.business_partners_v1(%L) #>> ''{partners,0,name}''', pg_temp.v(p_ws)), 'aal1')
$f$;
select is(pg_temp.partners(2, 'live'), 'Eva', 'the owner of the business reads its partners');
select is(pg_temp.partners(2, 'trying'), 'Eva', 'from either room');
select is(pg_temp.partners(3, 'live') like 'ERR DKN01%', true, 'the owner of the other room alone does not');
select is(pg_temp.partners(3, 'trying') like 'ERR DKN01%', true, 'nor by asking from that room');

select * from finish();
rollback;
