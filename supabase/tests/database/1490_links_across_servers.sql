-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Two businesses on different servers connect, seen from one of them; the messages of the other server are made here as it would
-- send them. The list of servers, the invitation, its opening and claim with every refusal, the agreement with an answer that is
-- lost, pause, resume, end, messages late or twice or changed, then the same from the side that accepts. Rolled back.
begin;
select plan(149);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8489-%s', lpad(n::text, 12, '0'))::uuid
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
-- a message of the other server, whose clock is p_shift seconds ahead
create or replace function pg_temp.peer(p_key text, p_key_id text, p_target uuid, p_event int, p_body jsonb, p_shift int default 0) returns jsonb language plpgsql as $f$
declare h jsonb;
begin
  h := jsonb_build_object('x-deskilo-protocol', '1', 'x-deskilo-purpose', 'business_link', 'x-deskilo-source', coalesce(pg_temp.v('source')::uuid, pg_temp.u(90)),
    'x-deskilo-target', coalesce(p_target, '00000000-0000-0000-0000-000000000000'), 'x-deskilo-event', pg_temp.u(p_event),
    'x-deskilo-timestamp', (floor(extract(epoch from now()))::bigint + p_shift)::text,
    'x-deskilo-digest', encode(extensions.digest(convert_to(p_body::text, 'UTF8'), 'sha256'), 'hex'), 'x-deskilo-key', p_key_id);
  return public.business_inbox_accept('POST', '/business-inbox', h || jsonb_build_object('x-deskilo-signature', pg_temp.sign(p_key, h)),
    encode(convert_to(p_body::text, 'UTF8'), 'base64'));
end $f$;
-- the business on the other server
create or replace function pg_temp.card() returns jsonb language sql as $f$
  select jsonb_build_object('name', 'Other GmbH', 'country', 'DE', 'tax_number', 'DE123', 'environment', 'test', 'origin', 'https://b.example.org',
    'installation_id', pg_temp.u(90), 'trade_business_id', pg_temp.u(91))
$f$;
-- it opens or claims the invitation; p_patch changes what it says
create or replace function pg_temp.claimed(p_kind text, p_event int, p_shift int default 0, p_patch jsonb default '{}') returns jsonb language sql as $f$
  select pg_temp.peer(public.remote_link_key(pg_temp.v('ticket'), 'deskilo-claim-v1|' || pg_temp.v('link')), 'claim:' || pg_temp.v('link'), null, p_event,
    jsonb_build_object('method', coalesce(p_patch ->> 'method', 'hmac-sha256-v1'), 'kind', p_kind, 'link_id', pg_temp.v('link'), 'generation', 1, 'side', coalesce(p_patch ->> 'side', 'seller'),
      'nonce', coalesce(p_patch ->> 'nonce', repeat('ef', 32)), 'card', pg_temp.card() || coalesce(p_patch -> 'card', '{}')), p_shift)
$f$;
-- a key of the link as the other server derives it
create or replace function pg_temp.key(p_direction text) returns text language sql as $f$
  select public.remote_link_keys(pg_temp.v('ticket'), pg_temp.v('link')::uuid, 1, pg_temp.v('answer')::jsonb #>> '{answer,nonce}', repeat('ef', 32)) ->> p_direction
$f$;
-- the other server tells something about the link
create or replace function pg_temp.told(p_kind text, p_event int, p_sequence int) returns jsonb language sql as $f$
  select pg_temp.peer(pg_temp.key('accepting-to-inviting'), 'link:' || pg_temp.v('link') || ':1:accepting-to-inviting', public.installation_id(), p_event,
    jsonb_build_object('method', 'hmac-sha256-v1', 'kind', p_kind, 'link_id', pg_temp.v('link'), 'generation', 1, 'sequence', p_sequence))
$f$;
-- the answer to the message taken last
create or replace function pg_temp.settled(p_result jsonb) returns jsonb language sql as $f$
  select public.business_outbox_settle((pg_temp.v('take')::jsonb ->> 'event_id')::uuid, (pg_temp.v('take')::jsonb ->> 'lease_token')::uuid, p_result)
$f$;
-- what person 1 sees of a link that waits for them: the fingerprint of it, of the new keys before the link itself
create or replace function pg_temp.seen(p_link uuid) returns text language sql as $f$
  select coalesce(x #>> '{renewal,seen}', x ->> 'seen') from jsonb_array_elements(
    pg_temp.as_user(1, 'select (public.remote_links_v1(pg_temp.v(''ws'')::uuid) -> ''links'')::text')::jsonb) x where x ->> 'link_id' = p_link::text
$f$;
-- an invitation for supplier p_party: its text, id and ticket are kept
create or replace function pg_temp.invited(p_k text, p_side text, p_party int, p_request int) returns void language plpgsql as $f$
declare v text;
begin
  v := pg_temp.as_user(1, format('select public.remote_link_invite_v1(%L, %L, %L, %L)->>''link_text''', pg_temp.v('ws'), p_side, pg_temp.u(p_party), pg_temp.u(p_request)));
  perform pg_temp.keep(p_k, v), pg_temp.keep('link', substring(v from 'link=([0-9a-f-]+)')), pg_temp.keep('ticket', split_part(v, '#', 2));
end $f$;

do $do$
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'link-' || n || '@deskilo.test', '', now(), now(), now()
    from generate_series(1, 2) n;
  insert into public.platform_admins (user_id) values (pg_temp.u(1));
  delete from public.push_config;
  insert into public.push_config (id, functions_url, anon_key) values (true, 'https://a.example.org/functions/v1', 'anon');
  perform pg_temp.as_user(1, format('select public.create_workspace_once(%L, ''Room 1'', ''FR'', ''EUR'', ''Europe/Paris'', ''dev'', true, ''{"environmentPairs": true}'')::text', pg_temp.u(5)));
  perform pg_temp.keep('ws', (select id::text from public.workspaces where name = 'Room 1' order by (environment = 'dev') desc limit 1));
  perform pg_temp.as_user(2, format('select public.create_workspace_once(%L, ''Room 2'', ''FR'', ''EUR'', ''Europe/Paris'', ''dev'', false, ''{}'')::text', pg_temp.u(6)));
  perform pg_temp.keep('ws2', (select id::text from public.workspaces where name = 'Room 2'));
  update public.workspaces set feature_flags = feature_flags || (select jsonb_object_agg(feature_key, true) from public.feature_registry_entries where countries is null)
   where id::text in (pg_temp.v('ws'), pg_temp.v('ws2'));
  insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u(13), pg_temp.v('ws2')::uuid, 'S-1', 'Their name there');
  insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u(11), pg_temp.v('ws')::uuid, 'S-1', 'Their name here');
end $do$;

-- the operator names the servers
select is(pg_temp.as_user(1, $q$select public.instance_linked_servers_v1()::text$q$), '{"origins": [], "own_origin": "https://a.example.org"}', 'no other server is named at first');
select ok(pg_temp.as_user(1, $q$select public.instance_linked_servers_set_v1(array['https://b.example.org'])::text$q$, 'aal1') like 'ERR%second factor%', 'changing the list needs the second factor');
select ok(pg_temp.as_user(2, $q$select public.instance_linked_servers_set_v1(array['https://b.example.org'])::text$q$) like 'ERR%operator%', 'only the operator changes it');
select is((select string_agg(x, ' ') from unnest(array['http://b.example.org', 'https://b.example.org/', 'https://b.example.org:8443', 'https://u@b.example.org', 'https://10.0.0.1', 'https://B.example.org', 'https://localhost', 'https://b.internal', 'https://b.example.org/x?y', 'https://[::1]', 'https://b.example.org.', 'https://0x7f.1']) x where public.server_origin_valid(x)), null::text, 'an address is https and a name in lower case, nothing else');
select ok(pg_temp.as_user(1, $q$select public.instance_linked_servers_set_v1(array['https://10.0.0.1'])::text$q$) like 'ERR DKS02%server_address%', 'another address is refused by its code');
select ok(pg_temp.as_user(1, $q$select public.instance_linked_servers_set_v1(array['https://a.example.org'])::text$q$) like 'ERR DKS02%own_server%', 'this server itself is refused');
select ok(pg_temp.as_user(1, $q$select public.remote_link_invite_v1(pg_temp.v('ws')::uuid, 'buyer', pg_temp.u(11), pg_temp.u(21))::text$q$) like 'ERR DKR06%', 'no server is named: no invitation');
select is(pg_temp.as_user(1, $q$select public.instance_linked_servers_set_v1(array['https://b.example.org', 'https://b.example.org', 'https://c.example.org'])->>'origins'$q$), '["https://b.example.org", "https://c.example.org"]', 'the operator names two servers');
-- the invitation
update public.workspaces set feature_flags = feature_flags || '{"businessesOnOtherServers": false}' where id = pg_temp.v('ws')::uuid;
select ok(pg_temp.as_user(1, $q$select public.remote_link_invite_v1(pg_temp.v('ws')::uuid, 'buyer', pg_temp.u(11), pg_temp.u(21))::text$q$) like 'ERR DKN01%', 'the function is off: no invitation');
update public.workspaces set feature_flags = feature_flags || '{"businessesOnOtherServers": true}' where id = pg_temp.v('ws')::uuid;
select ok(pg_temp.as_user(2, $q$select public.remote_link_invite_v1(pg_temp.v('ws')::uuid, 'buyer', pg_temp.u(11), pg_temp.u(21))::text$q$) like 'ERR DKN01%', 'somebody else makes none');
select ok(pg_temp.as_user(1, $q$select public.remote_link_invite_v1(pg_temp.v('ws')::uuid, 'buyer', pg_temp.u(99), pg_temp.u(21))::text$q$) like 'ERR DKU04%', 'nor for a supplier that is not there');
select pg_temp.invited('inv', 'buyer', 11, 21);
select ok(pg_temp.v('inv') ~ '^deskilo://connect\?server=a\.example\.org&link=[0-9a-f-]{36}#[0-9a-f]{64}$', 'the text holds the address, the id and the ticket, and no name');
select is(pg_temp.as_user(1, $q$select public.remote_link_invite_v1(pg_temp.v('ws')::uuid, 'buyer', pg_temp.u(11), pg_temp.u(21))->>'link_text'$q$), null::text, 'asked again, the text is not told a second time');
select is((select s.decrypted_secret from vault.decrypted_secrets s join public.remote_link_invitations i on i.ticket_secret_id = s.id where i.link_id = pg_temp.v('link')::uuid), pg_temp.v('ticket'), 'the ticket waits in Vault');
select is((select count(*) from public.trade_businesses)::int, 1, 'the business has its lasting id, its test copy has none');
select pg_temp.invited('inv', 'buyer', 11, 22);
select is((select count(*) from public.remote_link_invitations where revoked_at is not null and ticket_secret_id is null)::int, 1, 'a new invitation ends the older open one and its ticket');
-- opened from the other server
select is(pg_temp.claimed('link.open', 31) #>> '{answer,card,name}', 'Room 1', 'the other side sees who invites');
select is(pg_temp.claimed('link.open', 31, 0, '{"card": {"name": null, "country": null, "tax_number": null, "trade_business_id": null}}') #>> '{answer,card,name}', 'Room 1', 'without saying who looks');
select is(pg_temp.claimed('link.claim', 33, 0, '{"card": {"name": null}}') ->> 'outcome', 'malformed', 'refused: a claim says who claims');
select is(pg_temp.claimed('link.open', 31, 600) ->> 'outcome', 'applied', 'also with a clock that is wrong by ten minutes');
select is(pg_temp.claimed('link.open', 31, -1200) ->> 'outcome', 'clock_differs', 'twenty minutes are too many');
select is(pg_temp.peer(repeat('0', 64), 'claim:' || pg_temp.v('link'), null, 32, '{}'), '{"outcome": "unauthorized"}'::jsonb, 'without the ticket: unauthorized');
select is(pg_temp.peer(repeat('0', 64), 'claim:' || pg_temp.u(98), null, 32, '{}'), '{"outcome": "unauthorized"}'::jsonb, 'and the same for an invitation that does not exist');
-- the claim and its refusals
select is(pg_temp.claimed('link.claim', 33, 0, '{"card": {"environment": "live"}}') ->> 'outcome', 'environment_differs', 'refused: live with test');
select is(pg_temp.claimed('link.claim', 33, 0, '{"card": {"origin": "https://d.example.org"}}') ->> 'outcome', 'server_not_allowed', 'refused: a server that is not named');
select is(pg_temp.claimed('link.claim', 33, 0, '{"side": "buyer"}') ->> 'outcome', 'wrong_side', 'refused: two buyers');
select is(pg_temp.claimed('link.claim', 33, 0, '{"nonce": "12"}') ->> 'outcome', 'malformed', 'refused: no random number');
select is(pg_temp.claimed('link.claim', 33, 0, jsonb_build_object('card', jsonb_build_object('trade_business_id', (select trade_business_id from public.trade_businesses)))) ->> 'outcome', 'same_business', 'refused: the business itself');
update public.remote_link_invitations set expires_at = now() where link_id = pg_temp.v('link')::uuid;
select is(pg_temp.claimed('link.claim', 33) ->> 'outcome', 'invitation_expired', 'refused: too late');
update public.remote_link_invitations set expires_at = now() + interval '1 day' where link_id = pg_temp.v('link')::uuid;
select is((select count(*) from public.remote_business_links)::int, 0, 'no refusal made a link');
select is(pg_temp.claimed('link.claim', 33, 0, '{"method": "ed25519-v1"}') ->> 'outcome', 'unknown_method', 'refused: a way of signing this server does not know');
select pg_temp.keep('answer', pg_temp.claimed('link.claim', 33)::text);
select is(pg_temp.v('answer')::jsonb ->> 'outcome', 'applied', 'the claim is taken');
select is((select state from public.remote_business_links where link_id = pg_temp.v('link')::uuid), 'waiting_us', 'and now this business has to agree');
select is((jsonb_path_query_first(pg_temp.as_user(1, 'select public.my_waiting_v1()::text')::jsonb, '$[*] ? (@.workspace_id == $w)', jsonb_build_object('w', pg_temp.v('ws'))) #>> '{other_servers,count}'), '1', 'which waits in the list of who may agree');
update public.workspaces set feature_flags = feature_flags || '{"businessesOnOtherServers": false}' where id = pg_temp.v('ws')::uuid;
select is((jsonb_path_query_first(pg_temp.as_user(1, 'select public.my_waiting_v1()::text')::jsonb, '$[*] ? (@.workspace_id == $w)', jsonb_build_object('w', pg_temp.v('ws'))) #>> '{other_servers,count}'), '0', 'but not while the function is off');
update public.workspaces set feature_flags = feature_flags || '{"businessesOnOtherServers": true}' where id = pg_temp.v('ws')::uuid;
select is(pg_temp.claimed('link.claim', 33), jsonb_build_object('outcome', 'duplicate', 'answer', pg_temp.v('answer')::jsonb -> 'answer'), 'its answer was lost: the same claim gets the same answer');
select is(pg_temp.claimed('link.claim', 34) ->> 'outcome', 'invitation_used', 'a third business with the same invitation: used');
select is((select count(*) from vault.decrypted_secrets where decrypted_secret = pg_temp.v('ticket'))::int, 0, 'the ticket is gone');
select is((select s.decrypted_secret from vault.decrypted_secrets s join public.remote_business_links l on l.in_secret_id = s.id where l.link_id = pg_temp.v('link')::uuid), pg_temp.key('accepting-to-inviting'), 'both servers come to the same key');
select is(pg_temp.as_user(1, $q$select (public.remote_links_v1(pg_temp.v('ws')::uuid) #>> '{links,0,name}') || ' ' || (public.remote_links_v1(pg_temp.v('ws')::uuid) #>> '{links,0,server}')$q$), 'Other GmbH https://b.example.org', 'the person sees who answered, and from which server');
select ok(pg_temp.as_user(2, $q$select public.remote_links_v1(pg_temp.v('ws')::uuid)::text$q$) like 'ERR DKN01%', 'somebody else sees nothing');
select is(pg_temp.told('order.sent', 35, 2) ->> 'outcome', 'link_paused', 'nothing is taken before both agreed');
select ok(pg_temp.as_user(1, $q$select public.remote_link_invite_v1(pg_temp.v('ws')::uuid, 'buyer', pg_temp.u(11), pg_temp.u(23))::text$q$) like 'ERR DKR11%', 'this supplier has a link already');
-- agreeing, with an answer that is lost
select ok(pg_temp.as_user(2, $q$select public.remote_link_agree_v1(pg_temp.v('link')::uuid, 'x')::text$q$) like 'ERR DKU04%', 'to somebody else the link is unknown');
select pg_temp.keep('seen', pg_temp.seen(pg_temp.v('link')::uuid));
update public.remote_link_handshakes set peer_card = peer_card || '{"name": "Changed GmbH"}';
select ok(pg_temp.as_user(1, format('select public.remote_link_agree_v1(%L, %L)::text', pg_temp.v('link')::uuid, pg_temp.v('seen'))) like 'ERR DKR14%', 'what the other business says is not what the person saw: look again');
update public.remote_link_handshakes set peer_card = peer_card || '{"name": "Other GmbH"}';
select ok(pg_temp.as_user(1, format('select public.remote_link_agree_v1(%L, %L)::text', pg_temp.v('link')::uuid, null)) like 'ERR DKR14%', 'nor is it agreed to unseen');
select is(pg_temp.as_user(1, format('select public.remote_link_agree_v1(%L, %L)::text', pg_temp.v('link')::uuid, pg_temp.v('seen')))::jsonb ->> 'state', 'waiting_them', 'agreed: it waits for the other server');
select is(pg_temp.as_user(1, format('select public.remote_link_agree_v1(%L, %L)::text', pg_temp.v('link')::uuid, 'x'))::jsonb ->> 'replayed', 'true', 'agreed twice: once');
select pg_temp.keep('take', public.business_outbox_take(60)::text);
select is(pg_temp.v('take')::jsonb ->> 'url', 'https://b.example.org/functions/v1/business-inbox', 'the message goes to the server of the link');
select is(pg_temp.v('take')::jsonb #>> '{headers,x-deskilo-signature}', pg_temp.sign(pg_temp.key('inviting-to-accepting'), pg_temp.v('take')::jsonb -> 'headers'), 'signed with the key of that direction');
select is(public.business_outbox_take(60), null::jsonb, 'while it is under way nobody else sends it');
select is(public.business_outbox_settle((pg_temp.v('take')::jsonb ->> 'event_id')::uuid, pg_temp.u(97), '{"outcome": "applied"}') ->> 'state', 'lease_lost', 'only the holder of the lease books the answer');
select is(pg_temp.settled('{"outcome": "no_answer"}') ->> 'state', 'pending', 'no answer: it stays on the list');
select is((select state from public.remote_business_links where link_id = pg_temp.v('link')::uuid), 'waiting_them', 'and the link is not active');
select ok((select next_attempt_at between now() + interval '1 minute' and now() + interval '2 minutes' from public.business_outbox where state = 'pending'), 'the next try is a minute or so later');
update public.business_outbox set next_attempt_at = now();
select pg_temp.keep('take2', public.business_outbox_take(60)::text);
select is(jsonb_build_array(pg_temp.v('take2')::jsonb -> 'event_id', pg_temp.v('take2')::jsonb -> 'body'), jsonb_build_array(pg_temp.v('take')::jsonb -> 'event_id', pg_temp.v('take')::jsonb -> 'body'), 'sent again: the same id and the same text');
select pg_temp.keep('take', pg_temp.v('take2'));
select is(pg_temp.settled('{"outcome": "duplicate"}') ->> 'link', 'active', 'the other server has it: active');
select is((select count(*) from public.remote_link_handshakes)::int, 0, 'the key of the claim is gone');
-- pause, resume, order of messages, conflict
select is(pg_temp.told('link.paused', 41, 5) ->> 'outcome', 'applied', 'the other side pauses');
select is((select state from public.remote_business_links where link_id = pg_temp.v('link')::uuid), 'paused_them', 'and here it reads so');
select is(pg_temp.told('link.resumed', 42, 4) ->> 'outcome', 'superseded', 'an older message that comes late changes nothing');
select is(pg_temp.told('link.paused', 41, 6) ->> 'outcome', 'event_conflict', 'the same id with other content is not applied');
select is((select l.attention || ' ' || (i.conflict_body::jsonb ->> 'sequence') from public.remote_business_links l join public.business_inbox i using (link_id) where i.event_id = pg_temp.u(41)), 'event_conflict 6', 'it is kept for a person');
select is(pg_temp.as_user(1, $q$select public.remote_link_set_state_v1(pg_temp.v('link')::uuid, 'paused')->>'state'$q$), 'paused_us', 'paused here too: at once');
select is(pg_temp.told('link.resumed', 43, 7) ->> 'outcome', 'link_paused', 'and nothing its keys open is applied meanwhile, also not that the other side goes on');
select is((select state from public.remote_business_links where link_id = pg_temp.v('link')::uuid), 'paused_us', 'our own pause stays');
select is(pg_temp.as_user(1, $q$select public.remote_link_set_state_v1(pg_temp.v('link')::uuid, 'active')->>'state'$q$), 'paused_them', 'until it is taken back');
select is(pg_temp.told('link.resumed', 43, 7) ->> 'outcome', 'applied', 'the same message again: now it is taken');
select is(pg_temp.peer(pg_temp.key('inviting-to-accepting'), 'link:' || pg_temp.v('link') || ':1:accepting-to-inviting', public.installation_id(), 44, '{}') ->> 'outcome', 'unauthorized', 'the key of the other direction opens nothing');
-- the end, while a message is under way
update public.business_outbox set next_attempt_at = now() where state = 'pending';
select pg_temp.keep('take', public.business_outbox_take(60)::text);
select is(pg_temp.as_user(1, $q$select public.remote_link_set_state_v1(pg_temp.v('link')::uuid, 'ended')->>'state'$q$), 'ended', 'ended at once');
select is((select string_agg(kind || ' ' || state, ', ' order by sequence) from public.business_outbox), 'link.agreed delivered, link.paused cancelled, link.resumed cancelled, link.ended pending', 'what still waited is dropped, the end is told');
select is((select count(*) from public.business_outbox where state <> 'sending' and (lease_until is not null or lease_token is not null))::int, 0, 'and no lease is left behind');
select is(pg_temp.settled('{"outcome": "applied"}') ->> 'state', 'lease_lost', 'its late answer counts no more');
select is(pg_temp.told('link.resumed', 45, 8) ->> 'outcome', 'link_ended', 'an ended link takes nothing');
select is(pg_temp.told('link.ended', 46, 9) ->> 'outcome', 'applied', 'except the end');
select is(pg_temp.told('link.ended', 46, 9) ->> 'outcome', 'duplicate', 'and the same end again');
select ok(pg_temp.as_user(1, $q$select public.remote_link_set_state_v1(pg_temp.v('link')::uuid, 'active')::text$q$) like 'ERR DKR12%', 'an ended link does not come back');
alter table public.business_outbox disable trigger zz_system_columns_stamp;
update public.business_outbox set created_datetime = now() - interval '15 days', modified_datetime = now() where kind = 'link.ended';
alter table public.business_outbox enable trigger zz_system_columns_stamp;
select pg_temp.keep('take', public.business_outbox_take(60)::text);
select is(pg_temp.settled('{"outcome": "no_answer"}') ->> 'state', 'cancelled', 'an end nobody took for two weeks is given up');
-- this business opens an invitation of the other server; the server holds as many businesses as it takes
select public.store_setting(null, 'instance.max_businesses', '1', 'test', null);
select pg_temp.keep('ticket', repeat('ab', 32)), pg_temp.keep('link', pg_temp.u(50)::text), pg_temp.keep('peer_nonce', repeat('cd', 32));
select pg_temp.keep('text', 'deskilo://connect?server=b.example.org&link=' || pg_temp.u(50) || '#' || repeat('ab', 32));
select is((select string_agg(k, ',' order by k collate "C") from jsonb_object_keys((pg_temp.as_user(1, $q$select public.remote_link_open_v1(pg_temp.v('ws')::uuid, pg_temp.v('text'))->>'body'$q$))::jsonb -> 'card') k), 'environment,installation_id,origin', 'looking at an invitation tells the other server no name, country or tax number');
select is((pg_temp.as_user(1, $q$select public.remote_link_open_v1(pg_temp.v('ws')::uuid, pg_temp.v('text'))->>'url'$q$)), 'https://b.example.org/functions/v1/business-inbox', 'the question for the card goes to the server in the text');
select ok(pg_temp.as_user(1, $q$select public.remote_link_accept_v1(pg_temp.v('ws')::uuid, 'hello', 'buyer', pg_temp.u(11), pg_temp.u(51))::text$q$) like 'ERR DKR07%unreadable%', 'a text that is no invitation');
select ok(pg_temp.as_user(1, $q$select public.remote_link_accept_v1(pg_temp.v('ws')::uuid, replace(pg_temp.v('text'), 'b.example', 'd.example'), 'buyer', pg_temp.u(11), pg_temp.u(51))::text$q$) like 'ERR DKR06%', 'a server that is not named');
select ok(pg_temp.as_user(1, $q$select public.remote_link_accept_v1(pg_temp.v('ws')::uuid, replace(pg_temp.v('text'), 'b.example', 'a.example'), 'buyer', pg_temp.u(11), pg_temp.u(51))::text$q$) like 'ERR DKR10%same_server%', 'an invitation of this very server');
select ok(pg_temp.as_user(1, $q$select public.remote_link_accept_v1(pg_temp.v('ws')::uuid, pg_temp.v('text'), 'buyer', pg_temp.u(11), pg_temp.u(51))::text$q$)::jsonb ->> 'state' = 'waiting_them', 'accepted, on a server at its limit of businesses');
select is(pg_temp.as_user(1, $q$select public.remote_link_accept_v1(pg_temp.v('ws')::uuid, pg_temp.v('text'), 'buyer', pg_temp.u(11), pg_temp.u(51))::text$q$)::jsonb ->> 'replayed', 'true', 'asked twice: once');
select pg_temp.keep('take', public.business_outbox_take(60)::text);
select is(pg_temp.v('take')::jsonb #>> '{headers,x-deskilo-signature}', pg_temp.sign(public.remote_link_key(pg_temp.v('ticket'), 'deskilo-claim-v1|' || pg_temp.v('link')), pg_temp.v('take')::jsonb -> 'headers'), 'the claim is signed with the ticket');
select is(pg_temp.settled('{"outcome": "environment_differs"}'), '{"link": "ended", "state": "refused", "outcome": "environment_differs"}'::jsonb, 'refused there: the link ends here');
select ok(pg_temp.as_user(1, $q$select public.remote_link_accept_v1(pg_temp.v('ws')::uuid, pg_temp.v('text'), 'buyer', pg_temp.u(11), pg_temp.u(52))::text$q$)::jsonb ->> 'state' = 'waiting_them', 'the invitation may be tried again');
select pg_temp.keep('take', public.business_outbox_take(60)::text);
select pg_temp.keep('own_nonce', pg_temp.v('take')::jsonb ->> 'body');
select is(pg_temp.settled(jsonb_build_object('outcome', 'applied', 'answer', jsonb_build_object('nonce', repeat('cd', 32), 'generation', 1, 'card', pg_temp.card()))) ->> 'link', 'waiting_them', 'taken there: now the other business has to agree');
select is((select s.decrypted_secret from vault.decrypted_secrets s join public.remote_business_links l on l.in_secret_id = s.id where l.link_id = pg_temp.u(50)), public.remote_link_keys(repeat('ab', 32), pg_temp.u(50), 1, repeat('cd', 32), pg_temp.v('own_nonce')::jsonb ->> 'nonce') ->> 'inviting-to-accepting', 'the keys are made of the ticket and both random numbers');
select pg_temp.keep('in_key', (select s.decrypted_secret from vault.decrypted_secrets s join public.remote_business_links l on l.in_secret_id = s.id where l.link_id = pg_temp.u(50)));
select is(pg_temp.peer(pg_temp.v('in_key'), 'link:' || pg_temp.u(50) || ':1:inviting-to-accepting', public.installation_id(), 55, jsonb_build_object('method', 'hmac-sha256-v1', 'kind', 'link.agreed', 'link_id', pg_temp.u(50), 'generation', 1, 'sequence', 1)) ->> 'outcome', 'applied', 'the other business agrees');
select is((select state from public.remote_business_links where link_id = pg_temp.v('link')::uuid), 'active', 'and the link is active');
-- a server taken off the list, a message without an answer for two weeks
select is(pg_temp.as_user(1, $q$select public.remote_link_set_state_v1(pg_temp.v('link')::uuid, 'paused')->>'state'$q$), 'paused_us', 'paused');
select public.store_setting(null, 'instance.linked_servers', '"https://c.example.org"', 'test', null);
select is(public.business_outbox_take(60), null::jsonb, 'nothing goes to a server the operator took off the list');
select public.store_setting(null, 'instance.linked_servers', '"https://b.example.org"', 'test', null);
alter table public.business_outbox disable trigger zz_system_columns_stamp;
update public.business_outbox set next_attempt_at = now(), created_datetime = now() - interval '15 days', modified_datetime = now() where state = 'pending';
alter table public.business_outbox enable trigger zz_system_columns_stamp;
select pg_temp.keep('take', public.business_outbox_take(60)::text);
select is(pg_temp.settled('{"outcome": "no_answer"}') ->> 'state', 'pending', 'after two weeks it is still tried');
select is((select attention from public.remote_business_links where link_id = pg_temp.u(50)), 'undelivered', 'and a person is told');
select cmp_ok((jsonb_path_query_first(pg_temp.as_user(1, 'select public.my_waiting_v1()::text')::jsonb, '$[*] ? (@.workspace_id == $w)', jsonb_build_object('w', pg_temp.v('ws'))) #>> '{other_servers,count}')::int, '>=', 1, 'in the list of what waits for them');
select ok((select bool_and(public.business_outbox_pause(a) between interval '1 minute' and interval '6 hours') from generate_series(1, 60) a), 'the pauses are between a minute and six hours');
-- new keys for this link, asked for while it is paused and a message is under way; the other business has moved to another server
create or replace function pg_temp.newkey(p_direction text) returns text language sql as $f$
  select public.remote_link_keys(pg_temp.v('ticket'), pg_temp.u(50), pg_temp.v('gen')::int, pg_temp.v('inviting'), pg_temp.v('accepting')) ->> p_direction
$f$;
select public.store_setting(null, 'instance.linked_servers', '"https://b.example.org https://c.example.org"', 'test', null);
do $do$ declare v text; begin
  v := pg_temp.as_user(1, format('select public.remote_link_renew_v1(%L, %L)->>''link_text''', pg_temp.u(50), pg_temp.u(60)));
  perform pg_temp.keep('renewal', v), pg_temp.keep('ticket', split_part(v, '#', 2));
end $do$;
select ok(pg_temp.v('renewal') like 'deskilo://connect?server=a.example.org&link=' || pg_temp.u(50) || '#%', 'an invitation for the link that is there');
select is(pg_temp.peer(pg_temp.v('in_key'), 'link:' || pg_temp.u(50) || ':1:inviting-to-accepting', public.installation_id(), 61, jsonb_build_object('method', 'hmac-sha256-v1', 'kind', 'link.ended', 'link_id', pg_temp.u(50), 'generation', 1, 'sequence', 9)) ->> 'outcome', 'link_paused', 'nothing the old keys open is applied after the pause, not even an end');
select pg_temp.keep('source', pg_temp.u(92)::text), pg_temp.keep('accepting', repeat('ef', 32));
select is(pg_temp.claimed('link.claim', 62, 0, '{"card": {"origin": "https://c.example.org", "installation_id": "00000000-0000-4000-8489-000000000092", "trade_business_id": "00000000-0000-4000-8489-000000000093"}}') ->> 'outcome', 'other_business', 'another business does not get the link');
select pg_temp.keep('answer', pg_temp.claimed('link.claim', 63, 0, '{"card": {"origin": "https://c.example.org", "installation_id": "00000000-0000-4000-8489-000000000092"}}')::text);
select pg_temp.keep('inviting', pg_temp.v('answer')::jsonb #>> '{answer,nonce}'), pg_temp.keep('gen', pg_temp.v('answer')::jsonb #>> '{answer,generation}');
select is(pg_temp.v('gen'), '2', 'the same business from another server answers: the second generation');
select is((pg_temp.as_user(1, $q$select jsonb_path_query_first(public.remote_links_v1(pg_temp.v('ws')::uuid), '$.links[*] ? (@.renewal != null)')::text$q$)::jsonb -> 'renewal') - '{name,country,tax_number,seen}'::text[], '{"state": "waiting_us", "server": "https://c.example.org", "server_changed": true}'::jsonb, 'the person sees plainly that the server changed');
update public.business_outbox set next_attempt_at = now() where state = 'pending';
select pg_temp.keep('take', public.business_outbox_take(60)::text);
select is(pg_temp.v('take')::jsonb ->> 'origin', 'https://b.example.org', 'without the agreement nothing goes to the new server');
select is(split_part(pg_temp.v('take')::jsonb #>> '{headers,x-deskilo-key}', ':', 3), '1', 'and the old keys go on');
select pg_temp.keep('old', pg_temp.v('take'));
select ok(pg_temp.as_user(1, format('select public.remote_link_agree_v1(%L, %L)::text', pg_temp.u(50), pg_temp.v('seen'))) like 'ERR DKR14%', 'another server than the one seen before: look again');
select is(pg_temp.as_user(1, format('select public.remote_link_agree_v1(%L, %L)::text', pg_temp.u(50), pg_temp.seen(pg_temp.u(50))))::jsonb ->> 'replayed', 'false', 'agreed');
select is(pg_temp.settled('{"outcome": "link_ended"}') ->> 'state', 'lease_lost', 'the old server answers late: it does not count for the new link');
select is((select generation || ' ' || peer_origin || ' ' || state from public.remote_business_links where link_id = pg_temp.u(50)), '2 https://c.example.org paused_us', 'the new keys and the new address count, and the pause stays');
select pg_temp.keep('take', public.business_outbox_take(60)::text);
select is(pg_temp.v('take')::jsonb ->> 'origin' || ' ' || ((pg_temp.v('take')::jsonb ->> 'body')::jsonb ->> 'kind'), 'https://c.example.org link.agreed', 'the agreement goes first');
select is(public.business_outbox_take(60), null::jsonb, 'and the rest waits for its answer');
select is(pg_temp.settled('{"outcome": "applied"}') ->> 'state', 'delivered', 'answered');
select pg_temp.keep('take', public.business_outbox_take(60)::text);
select is(jsonb_build_array(pg_temp.v('take')::jsonb -> 'event_id', pg_temp.v('take')::jsonb -> 'body'), jsonb_build_array(pg_temp.v('old')::jsonb -> 'event_id', pg_temp.v('old')::jsonb -> 'body'), 'the message under way: the same id, the same text');
select is(pg_temp.v('take')::jsonb #>> '{headers,x-deskilo-signature}', pg_temp.sign(pg_temp.newkey('inviting-to-accepting'), pg_temp.v('take')::jsonb -> 'headers'), 'with the new key');
select is(pg_temp.settled('{"outcome": "duplicate"}') ->> 'state', 'delivered', 'it had arrived before: taken once');
select pg_temp.keep('source', pg_temp.u(90)::text);
select is(pg_temp.peer(pg_temp.v('in_key'), 'link:' || pg_temp.u(50) || ':1:inviting-to-accepting', public.installation_id(), 64, jsonb_build_object('method', 'hmac-sha256-v1', 'kind', 'link.ended', 'link_id', pg_temp.u(50), 'generation', 1, 'sequence', 9)) ->> 'outcome', 'unauthorized', 'the old keys open nothing any more');
select pg_temp.keep('source', pg_temp.u(92)::text);
select is(pg_temp.peer(pg_temp.v('in_key'), 'link:' || pg_temp.u(50) || ':1:inviting-to-accepting', public.installation_id(), 64, jsonb_build_object('method', 'hmac-sha256-v1', 'kind', 'link.ended', 'link_id', pg_temp.u(50), 'generation', 1, 'sequence', 9)) ->> 'outcome', 'unauthorized', 'also from the new server');
select is(pg_temp.peer(pg_temp.newkey('accepting-to-inviting'), concat_ws(':', 'link', pg_temp.u(50), pg_temp.v('gen'), 'accepting-to-inviting'), public.installation_id(), 55, jsonb_build_object('method', 'hmac-sha256-v1', 'kind', 'link.agreed', 'link_id', pg_temp.u(50), 'generation', 1, 'sequence', 1)) ->> 'outcome', 'duplicate', 'a message taken with the old keys and repeated with the new ones is applied once');
select is(pg_temp.peer(pg_temp.newkey('accepting-to-inviting'), concat_ws(':', 'link', pg_temp.u(50), pg_temp.v('gen'), 'accepting-to-inviting'), public.installation_id(), 65, jsonb_build_object('method', 'hmac-sha256-v1', 'kind', 'link.paused', 'link_id', pg_temp.u(50), 'generation', 1, 'sequence', 2)) ->> 'outcome', 'applied', 'the new keys work');
select is(pg_temp.as_user(1, $q$select public.remote_link_set_state_v1(pg_temp.u(50), 'active')->>'state'$q$), 'paused_them', 'our pause ends');
update public.business_outbox set next_attempt_at = now() where state = 'pending';
select pg_temp.keep('take', public.business_outbox_take(60)::text);
select is(pg_temp.as_user(1, $q$select public.remote_link_set_state_v1(pg_temp.u(50), 'paused')->>'state'$q$), 'paused_us', 'paused while a message is under way');
select is(pg_temp.settled('{"outcome": "link_ended"}') ->> 'state', 'lease_lost', 'its late answer counts no more');
select is(pg_temp.as_user(1, $q$select public.remote_link_set_state_v1(pg_temp.u(50), 'active')->>'state'$q$), 'paused_them', 'and on again');
select is(pg_temp.peer(pg_temp.newkey('accepting-to-inviting'), concat_ws(':', 'link', pg_temp.u(50), pg_temp.v('gen'), 'accepting-to-inviting'), public.installation_id(), 66, jsonb_build_object('method', 'hmac-sha256-v1', 'kind', 'link.resumed', 'link_id', pg_temp.u(50), 'generation', 1, 'sequence', 3)) ->> 'outcome', 'applied', 'and theirs');
update public.business_outbox set state = 'delivered' where state = 'pending';
-- the other side asks for new keys; this one accepts for the same supplier only
insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u(12), pg_temp.v('ws')::uuid, 'S-2', 'Another');
select pg_temp.keep('text', 'deskilo://connect?server=c.example.org&link=' || pg_temp.u(50) || '#' || repeat('ba', 32)), pg_temp.keep('key2', pg_temp.newkey('accepting-to-inviting'));
select ok(pg_temp.as_user(1, $q$select public.remote_link_accept_v1(pg_temp.v('ws')::uuid, pg_temp.v('text'), 'buyer', pg_temp.u(12), pg_temp.u(70))::text$q$) like 'ERR DKR11%', 'not for another supplier');
select is(pg_temp.as_user(1, $q$select public.remote_link_accept_v1(pg_temp.v('ws')::uuid, pg_temp.v('text'), 'buyer', pg_temp.u(11), pg_temp.u(71))::text$q$)::jsonb ->> 'state', 'active', 'accepted: the link goes on meanwhile');
select pg_temp.keep('take', public.business_outbox_take(60)::text);
select is(pg_temp.settled('{"outcome": "invitation_expired"}'), '{"link": "active", "state": "refused", "outcome": "invitation_expired"}'::jsonb, 'refused there: the link keeps the keys it has');
select is(pg_temp.as_user(1, $q$select public.remote_link_accept_v1(pg_temp.v('ws')::uuid, pg_temp.v('text'), 'buyer', pg_temp.u(11), pg_temp.u(72))::text$q$)::jsonb ->> 'state', 'active', 'tried again');
select pg_temp.keep('take', public.business_outbox_take(60)::text);
select pg_temp.keep('accepting', (pg_temp.v('take')::jsonb ->> 'body')::jsonb ->> 'nonce');
select is(pg_temp.settled(jsonb_build_object('outcome', 'applied', 'answer', jsonb_build_object('nonce', repeat('cd', 32), 'generation', 3,
  'card', pg_temp.card() || '{"origin": "https://c.example.org", "installation_id": "00000000-0000-4000-8489-000000000092"}'))) ->> 'state', 'delivered', 'taken there');
select is(pg_temp.peer(pg_temp.v('key2'), concat_ws(':', 'link', pg_temp.u(50), pg_temp.v('gen'), 'accepting-to-inviting'), public.installation_id(), 73, jsonb_build_object('method', 'hmac-sha256-v1', 'kind', 'link.paused', 'link_id', pg_temp.u(50), 'generation', 1, 'sequence', 4)) ->> 'outcome', 'applied', 'until the other side agrees the keys before still open');
select pg_temp.keep('ticket', repeat('ba', 32)), pg_temp.keep('inviting', repeat('cd', 32)), pg_temp.keep('gen', '3');
select is(pg_temp.peer(pg_temp.newkey('inviting-to-accepting'), concat_ws(':', 'link', pg_temp.u(50), pg_temp.v('gen'), 'inviting-to-accepting'), public.installation_id(), 74, jsonb_build_object('method', 'hmac-sha256-v1', 'kind', 'link.resumed', 'link_id', pg_temp.u(50), 'generation', 3, 'sequence', 5)) ->> 'outcome', 'applied', 'a message with the new keys says that it agreed');
select is((select generation || ' ' || state || ' ' || (select count(*) from public.remote_link_handshakes) from public.remote_business_links where link_id = pg_temp.u(50)), '3 active 0', 'the third generation counts');
select is(pg_temp.peer(pg_temp.v('key2'), concat_ws(':', 'link', pg_temp.u(50), 2, 'accepting-to-inviting'), public.installation_id(), 75, '{}') ->> 'outcome', 'unauthorized', 'and the second opens nothing');
-- the id in the text of an invitation is whatever its writer wrote: here the one of another business's open invitation
do $do$ declare v text; begin
  v := pg_temp.as_user(2, format('select public.remote_link_invite_v1(%L, ''buyer'', %L, %L)->>''link_text''', pg_temp.v('ws2'), pg_temp.u(13), pg_temp.u(80)));
  perform pg_temp.keep('link', substring(v from 'link=([0-9a-f-]+)')), pg_temp.keep('ticket', split_part(v, '#', 2)), pg_temp.keep('source', pg_temp.u(90)::text);
end $do$;
select ok(pg_temp.as_user(2, format('select public.remote_link_open_v1(%L, %L)::text', pg_temp.v('ws2'),
  'deskilo://connect?server=a.example.org&link=' || pg_temp.v('link') || '#' || pg_temp.v('ticket'))) like 'ERR DKR10%same_business%', 'its own writer opens it: that is the same business');
select ok(pg_temp.as_user(1, format('select public.remote_link_accept_v1(%L, %L, ''buyer'', %L, %L)::text', pg_temp.v('ws'),
  'deskilo://connect?server=b.example.org&link=' || pg_temp.v('link') || '#' || repeat('ab', 32), pg_temp.u(12), pg_temp.u(81))) like 'ERR DKR07%"used"%',
  'refused like an invitation that was used, so nobody learns that it exists');
select ok(pg_temp.as_user(1, $q$select public.remote_link_set_state_v1(pg_temp.v('link')::uuid, 'ended')::text$q$) like 'ERR DKU04%', 'and there is nothing to end');
select ok(pg_temp.as_user(1, $q$select public.remote_link_withdraw_v1(pg_temp.v('link')::uuid)::text$q$) like 'ERR DKU04%', 'nor to withdraw');
insert into public.remote_business_links (link_id, workspace_id, inviting, side, supplier_id, state, peer_origin)
values (pg_temp.v('link')::uuid, pg_temp.v('ws')::uuid, false, 'buyer', pg_temp.u(12), 'waiting_them', 'https://b.example.org');
select is(pg_temp.claimed('link.claim', 82) ->> 'outcome', 'invitation_used', 'an id that a link of another business has: refused');
do $do$ begin perform public.remote_link_end(pg_temp.v('link')::uuid, true); end $do$;
select is((select revoked_at is null and ticket_secret_id is not null from public.remote_link_invitations where link_id = pg_temp.v('link')::uuid), true, 'that link ends: the invitation of the other business stays open');
delete from public.remote_business_links where link_id = pg_temp.v('link')::uuid;
select is(pg_temp.claimed('link.claim', 82) ->> 'outcome', 'applied', 'and can still be used');
select ok(pg_temp.as_user(1, format('select public.remote_link_accept_v1(%L, %L, ''buyer'', %L, %L)::text', pg_temp.v('ws'),
  'deskilo://connect?server=b.example.org&link=' || pg_temp.v('link') || '#' || repeat('ab', 32), pg_temp.u(12), pg_temp.u(83))) like 'ERR DKR07%"used"%',
  'the link of another business: the same words');
select is((select w.id::text || ' ' || l.state from public.remote_business_links l join public.workspaces w on w.id = l.workspace_id where l.link_id = pg_temp.v('link')::uuid), pg_temp.v('ws2') || ' waiting_us', 'and it is untouched');
-- a message whose sender died on the way, its server off the list since: it waits, and the message of another business goes
select is(pg_temp.as_user(1, $q$select public.remote_link_set_state_v1(pg_temp.u(50), 'paused')->>'replayed'$q$), 'false', 'one business has a message for a server');
update public.business_outbox set state = 'sending', lease_token = gen_random_uuid(), lease_until = now() - interval '1 minute', next_attempt_at = now() - interval '1 minute' where link_id = pg_temp.u(50) and state = 'pending';
do $do$ begin perform pg_temp.as_user(1, $q$select public.instance_linked_servers_set_v1(array['https://b.example.org'])::text$q$); end $do$;
select is(pg_temp.as_user(2, format('select public.remote_link_agree_v1(%L, public.remote_links_v1(%L) #>> ''{links,0,seen}'')::text', pg_temp.v('link'), pg_temp.v('ws2')))::jsonb ->> 'state', 'waiting_them', 'another has one for a server that is still allowed');
select is(public.business_outbox_take(60) ->> 'origin', 'https://b.example.org', 'the second is handed out');
select is((select string_agg(state || ' ' || outcome || ' ' || (lease_token is null and lease_until is null), ',') from public.business_outbox where link_id = pg_temp.u(50) and settled_at is null), 'pending server_not_allowed true', 'the first waits without a lease');
-- a test copy, the tables, a business that goes
select is((select count(*) from public.workspaces w join public.trade_businesses t on t.workspace_id = w.id where w.id::text not in (pg_temp.v('ws'), pg_temp.v('ws2')))::int, 0, 'the test copy never has the id');
select is((select count(*) from unnest(array['trade_businesses', 'remote_link_invitations', 'remote_business_links', 'remote_link_handshakes', 'business_outbox', 'business_inbox']) x where has_table_privilege('authenticated', 'public.' || x, 'select') or has_table_privilege('anon', 'public.' || x, 'select'))::int, 0, 'no client reads the tables');
delete from public.remote_business_links;
delete from public.remote_link_invitations;
select is((select count(*) from vault.secrets where name like 'deskilo_remote_link_%')::int, 0, 'with the links their secrets leave Vault');
select * from finish();
rollback;
