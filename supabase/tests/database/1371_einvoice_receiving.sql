-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Suppliers' invoices received from the platform: who reads the documents and their originals, one document once, the
-- states that hold together, the lease that guards every write, how far an account is read, the switch and its refusals,
-- the schedule's quiet cases, the export and the deletion of a business. Rolled back.
begin;
select plan(127);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select ('00000000-0000-4000-8000-0013690000' || lpad(n::text, 2, '0'))::uuid
$f$;
-- Signs a person in; p_client is the assistant's client id of a delegated token.
create or replace function pg_temp.as_user(p_user int, p_client text default null) returns void language sql as $f$
  select set_config('request.jwt.claims', jsonb_strip_nulls(jsonb_build_object(
    'sub', pg_temp.u(p_user), 'role', 'authenticated', 'client_id', p_client))::text, true),
         set_config('request.jwt.claim.sub', pg_temp.u(p_user)::text, true)
$f$;

do $seed$
declare
  n int;
begin
  -- 1 owns business A and C, 2 is a plain member of A, 3 owns business B
  for n in 1..3 loop
    insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
    values (pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
            'receive' || n || '@example.test', '', now(), now(), now());
  end loop;
  for n in 11..13 loop
    insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
    values (pg_temp.u(n), 'Receive ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(case n when 12 then 3 else 1 end),
            '{"standaloneInvoicing": true, "invoicing": true, "einvoiceCustomerDelivery": true, "environmentPairs": true, "workspaceLibrary": true}');
  end loop;
  insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
    (pg_temp.u(21), pg_temp.u(11), pg_temp.u(1), true, true, 'active'),
    (pg_temp.u(22), pg_temp.u(11), pg_temp.u(2), false, false, 'active'),
    (pg_temp.u(23), pg_temp.u(12), pg_temp.u(3), true, true, 'active'),
    (pg_temp.u(24), pg_temp.u(13), pg_temp.u(1), true, true, 'active')
  on conflict do nothing;
  -- no other business of the project is read or counted here (rolled back)
  update public.einvoice_receive_states set receiving = false;
  delete from public.push_config;
  perform vault.update_secret(id, new_name => name || '_test_hidden_' || gen_random_uuid()::text)
     from vault.secrets where name = 'deskilo_einvoice_receive_secret';
end;
$seed$;

create or replace function pg_temp.connect(p_ws int, p_client text) returns void language plpgsql as $f$
begin
  perform public.set_einvoice_credentials(pg_temp.u(p_ws), jsonb_build_object('provider', 'fr_pa',
    'base_url', 'https://platform.example.test/flow', 'token_url', 'https://platform.example.test/token',
    'client_id', p_client, 'client_secret', 'test-only'));
end
$f$;
create or replace function pg_temp.state(p_ws int default 11) returns public.einvoice_receive_states language sql as $f$
  select * from public.einvoice_receive_states where workspace_id = pg_temp.u(p_ws)
$f$;
-- A run of its own claims; answers the business's number, or 'none', and keeps the lease and what came with it.
create or replace function pg_temp.claim(p_run uuid default gen_random_uuid()) returns text language plpgsql as $f$
declare
  r record;
begin
  select * into r from public.einvoice_receive_claim_v1(p_run, 120);
  if r.workspace_id is null then return 'none'; end if;
  perform set_config('t.lease', r.lease_token::text, true), set_config('t.claim', to_jsonb(r)::text, true);
  return (select replace(name, 'Receive ', '') from public.workspaces where id = r.workspace_id);
end
$f$;
create or replace function pg_temp.claimed(p_key text) returns text language sql as $f$
  select current_setting('t.claim')::jsonb ->> p_key
$f$;
create or replace function pg_temp.store(p_flow text, p_content text default 'PHgvPg==', p_reason text default null,
  p_type text default 'xml', p_name text default 'a.xml', p_ws int default 11, p_xml text default null) returns text language sql as $f$
  select public.einvoice_receive_store_v1(pg_temp.u(p_ws), current_setting('t.lease')::uuid, p_flow, p_name, p_type,
    p_content, p_xml, p_reason, '2026-12-01T10:00:00Z')
$f$;
create or replace function pg_temp.known(p_flows text[], p_ws int default 11) returns text[] language sql as $f$
  select public.einvoice_receive_known_v1(pg_temp.u(p_ws), current_setting('t.lease')::uuid, p_flows)
$f$;
create or replace function pg_temp.opening(p_flow text) returns boolean language sql as $f$
  select public.einvoice_receive_opening_v1(pg_temp.u(11), current_setting('t.lease')::uuid, p_flow)
$f$;
create or replace function pg_temp.page(p_step text, p_cursor text, p_highest timestamptz) returns boolean language sql as $f$
  select public.einvoice_receive_page_v1(pg_temp.u(11), current_setting('t.lease')::uuid, p_step, p_cursor, p_highest)
$f$;
create or replace function pg_temp.finish(p_result jsonb) returns boolean language sql as $f$
  select public.einvoice_receive_finish_v1(pg_temp.u(11), current_setting('t.lease')::uuid, p_result)
$f$;
-- The refusal's detail, or 'on' when receiving was switched.
create or replace function pg_temp.switch_on(p_ws int) returns text language plpgsql as $f$
declare
  v_detail text;
begin
  perform public.set_einvoice_receiving_v1(pg_temp.u(p_ws), true);
  return 'on';
exception when sqlstate 'DKI14' then
  get stacked diagnostics v_detail = pg_exception_detail;
  return v_detail;
end
$f$;

-- The calls that wait for this function, with the secret each carries; null when there is none. Other calls are not counted.
create or replace function pg_temp.posted() returns jsonb language sql as $f$
  select jsonb_agg(jsonb_build_array(q.url, q.headers ->> 'x-deskilo-receive-secret')) from net.http_request_queue q
   where q.url like '%/receive-e-invoice'
$f$;

-- ── the schedule while nobody receives ──
select is(public.einvoice_receive_tick(), 'idle', 'nobody has receiving on: the schedule does nothing');
select is(pg_temp.posted(), null, 'and posts nothing');
select is((select count(*)::int from public.einvoice_receive_states where workspace_id in (pg_temp.u(11), pg_temp.u(12), pg_temp.u(13))), 0,
  'and writes no row');

-- ── the switch ──
select pg_temp.as_user(1);
select is(public.einvoice_receiving_v1(pg_temp.u(11)), '{"receiving": false, "ever_on": false, "last_success_at": null, "last_error": null}'::jsonb,
  'receiving is off by default');
select is(pg_temp.switch_on(11), 'provider', 'without a connection it does not turn on');
select public.set_einvoice_credentials(pg_temp.u(11), '{"provider": "peppol", "base_url": "https://a.example.test", "api_key": "k"}');
select is(pg_temp.switch_on(11), 'provider', 'nor with another kind of platform');
select public.clear_einvoice_credentials(pg_temp.u(11));
select public.set_einvoice_credentials(pg_temp.u(11), '{"provider": "fr_pa", "base_url": "https://platform.example.test/flow"}');
select is(pg_temp.switch_on(11), 'incomplete', 'nor while a field is missing');
select pg_temp.connect(11, 'account-one');
update public.workspaces set feature_flags = feature_flags || '{"einvoiceCustomerDelivery": false}' where id = pg_temp.u(11);
select is(pg_temp.switch_on(11), 'feature_off', 'nor while e-invoicing is off');
update public.workspaces set feature_flags = feature_flags || '{"einvoiceCustomerDelivery": true}' where id = pg_temp.u(11);
select is(pg_temp.switch_on(11), 'on', 'with the four fields it does');
select is(public.einvoice_receiving_v1(pg_temp.u(11)) ->> 'receiving', 'true', 'and says so');
select pg_temp.as_user(2);
select throws_ok($$select public.set_einvoice_receiving_v1(pg_temp.u(11), false)$$, 'DKN01', NULL, 'a member without the right does not switch it');
select throws_ok($$select public.einvoice_receiving_v1(pg_temp.u(11))$$, 'DKN01', NULL, 'nor reads how it stands');
select pg_temp.as_user(3);
select throws_ok($$select public.set_einvoice_receiving_v1(pg_temp.u(11), false)$$, 'DKN01', NULL, 'the owner of another business does not switch it');
select pg_temp.as_user(1, 'assistant');
select throws_ok($$select public.set_einvoice_receiving_v1(pg_temp.u(11), false)$$, 'DKN01', NULL, 'an assistant does not switch it');
select throws_ok($$select public.einvoice_receiving_v1(pg_temp.u(11))$$, 'DKN01', NULL, 'nor reads how it stands');
select pg_temp.as_user(1);

-- ── the schedule once a business receives ──
select is(public.einvoice_receive_tick(), 'not_configured', 'without the functions URL and the secret nothing is posted');
insert into public.push_config (id, functions_url, anon_key) values (true, 'https://functions.example.test', 'public-test-key');
select is(public.einvoice_receive_tick(), 'not_configured', 'nor without the secret');
select is(pg_temp.posted(), null, 'nothing went out');
select ok((pg_temp.state()).last_error is null and (pg_temp.state()).last_attempt_at is null, 'and the business sees no error');
select vault.create_secret('test-only-receive', 'deskilo_einvoice_receive_secret');
select is(public.einvoice_receive_tick(), 'posted', 'with both it posts');
select is(pg_temp.posted(),
  '[["https://functions.example.test/receive-e-invoice", "test-only-receive"]]'::jsonb, 'once, to receive-e-invoice, with the secret');

-- ── the claim and the lease ──
select set_config('t.run', gen_random_uuid()::text, true);
select is(pg_temp.claim(current_setting('t.run')::uuid), '11', 'the business that receives is claimed');
select is((pg_temp.claimed('config')::jsonb ->> 'client_id') || '|' || (pg_temp.claimed('config')::jsonb ->> 'client_secret'),
  'account-one|test-only', 'with its account');
select ok(pg_temp.claimed('read_position') is null and pg_temp.claimed('search_cursor') is null, 'and nothing read yet');
select is(pg_temp.claim(), 'none', 'under a live lease it is not claimed again');

select is(pg_temp.store('flow-1'), 'stored', 'a document is stored');
select is(pg_temp.store('flow-1', 'PHkvPg=='), 'known', 'the same flow again is known');
select is((select array_agg(convert_from(source_bytes, 'UTF8') || '|' || state) from public.einvoice_deliveries where workspace_id = pg_temp.u(11)),
  array['<x/>|waiting'], 'it stands once, as it came first');
select is((select document_hash from public.einvoice_deliveries where workspace_id = pg_temp.u(11)),
  encode(sha256('<x/>'::bytea), 'hex'), 'with the server''s own hash of its bytes');
select is(pg_temp.store('flow-2', null, 'too_large', null, 'b.pdf'), 'stored', 'a document without bytes is stored with its reason');
select throws_ok($$select pg_temp.store('flow-3', null)$$, '23514', NULL, 'without bytes and without a reason it is refused');
select throws_ok($$select pg_temp.store('flow-3', null, 'the platform said no')$$, 'DK409', NULL, 'a reason is a fixed key');
select is(pg_temp.known(array['flow-9', 'flow-2', 'flow-1']), array['flow-1', 'flow-2'], 'the stored ones among some flows are named');
select is(pg_temp.known(array['flow-1'], 12), '{}'::text[], 'another business has none of them');
select is(public.einvoice_receive_known_v1(pg_temp.u(11), gen_random_uuid(), array['flow-1']), '{}'::text[], 'nor hears whoever does not hold the lease');

-- a PDF: its bytes as they came, its data beside them
select is(pg_temp.store('flow-pdf', 'JVBERi0=', null, 'pdf', 'c.pdf', p_xml => '<cii/>'), 'stored', 'a PDF is stored with its data');
select is(pg_temp.store('flow-bare', 'JVBERi0=', 'no_data', 'pdf', 'd.pdf'), 'stored', 'a PDF without data is stored with the reason');
select throws_ok($$select pg_temp.store('flow-3', 'JVBERi0=', null, 'pdf', 'e.pdf')$$, '23514', NULL, 'it cannot wait without its data');
select throws_ok($$select pg_temp.store('flow-3', p_xml => '<cii/>')$$, '23514', NULL, 'and an XML has no second one beside it');

-- a file that stops the function while it is read: counted before, cleared by the storing
select ok(pg_temp.opening('flow-7') and pg_temp.opening('flow-7') and pg_temp.opening('flow-8'), 'a PDF is counted before it is read');
select is((pg_temp.state()).undelivered, '{"flow-7": 2, "flow-8": 1}'::jsonb, 'each time, beside the others');
select is(pg_temp.store('flow-7', 'JVBERi0=', 'not_processed', 'pdf', 'f.pdf'), 'stored', 'given up, it keeps its bytes and says why');
select is((pg_temp.state()).undelivered, '{"flow-8": 1}'::jsonb, 'and storing it clears its count, no other');
delete from public.einvoice_deliveries where flow_id = 'flow-7';

-- ── the states hold together ──
select throws_ok($$update public.einvoice_deliveries set state = 'filed' where flow_id = 'flow-1'$$, '23514', NULL,
  'filed needs its place in the inbox');
select throws_ok($$update public.einvoice_deliveries set state = 'set_aside' where flow_id = 'flow-1'$$, '23514', NULL,
  'set aside needs a reason');
select throws_ok($$update public.einvoice_deliveries set state = 'waiting', reason = null where flow_id = 'flow-2'$$, '23514', NULL,
  'without bytes it cannot wait');

-- ── the position ──
select is(pg_temp.page('next', 'c2', '2026-12-05T10:00:00Z'), true, 'a page is done');
select ok((pg_temp.state()).read_position is null and (pg_temp.state()).search_cursor = 'c2', 'the cursor is kept, the position has not moved');
select is(pg_temp.page('end', null, '2026-12-03T10:00:00Z'), true, 'the search reached its end');
select ok((pg_temp.state()).read_position = '2026-12-05T10:00:00Z' and (pg_temp.state()).search_cursor is null
          and (pg_temp.state()).search_highest is null, 'the position is the highest time of the whole search');
select pg_temp.page('end', null, now() + interval '2 days');
select is((pg_temp.state()).read_position, '2026-12-05T10:00:00Z'::timestamptz, 'a time days ahead of the clock does not move it');
select pg_temp.page('next', 'c3', '2026-12-09T10:00:00Z');
select pg_temp.page('restart', null, null);
select ok((pg_temp.state()).read_position = '2026-12-05T10:00:00Z' and (pg_temp.state()).search_cursor is null
          and (pg_temp.state()).search_highest is null, 'a dropped search leaves the position');

-- ── the end of a round ──
select is(pg_temp.finish('{"pages": 1, "stored": 2, "complete": true, "failure": null, "words": "of the platform"}'), true, 'the result is taken');
select ok((pg_temp.state()).lease_token is null and (pg_temp.state()).last_success_at = now()
          and not (pg_temp.state()).last_result ? 'words', 'the lease is free, the success noted, nothing else of the answer kept');
select is(pg_temp.store('flow-4'), 'lease_lost', 'without the lease no document is stored');
select ok(not pg_temp.opening('flow-4') and (pg_temp.state()).undelivered = '{}'::jsonb, 'nor a reading counted');
select ok(not pg_temp.page('next', 'c9', now()) and not pg_temp.finish('{"complete": true}') and (pg_temp.state()).search_cursor is null
          and not exists (select 1 from public.einvoice_deliveries where flow_id = 'flow-4'), 'no page and no result is taken, nothing is written');
select is(pg_temp.claim(current_setting('t.run')::uuid), 'none', 'the same run does not read it twice');

select is(pg_temp.claim(), '11', 'the next run does');
select pg_temp.finish('{"undelivered": {"flow-7": 2}, "failure": {"kind": "unreachable", "status": 503, "body": "secret words"}}');
select ok((pg_temp.state()).last_error = '{"kind": "unreachable", "status": 503}'::jsonb and (pg_temp.state()).failures = 1
          and (pg_temp.state()).next_attempt_at = now() + interval '5 minutes' and (pg_temp.state()).undelivered = '{"flow-7": 2}'::jsonb,
  'a failure keeps its kind and status only, and is retried soon');
select is(pg_temp.claim(), 'none', 'not before its time');
update public.einvoice_receive_states set next_attempt_at = null where workspace_id = pg_temp.u(11);
select pg_temp.claim();
select pg_temp.finish('{"failure": {"kind": "refused", "status": 401}}');
select is((pg_temp.state()).next_attempt_at, now() + interval '24 hours', 'a refused key waits a day');

-- ── another account, and none ──
select pg_temp.connect(11, 'account-two');
update public.einvoice_credentials set updated_at = now() + interval '1 second' where workspace_id = pg_temp.u(11);
select is(pg_temp.claim(), '11', 'new keys end the wait');
select ok(pg_temp.claimed('read_position') is null and pg_temp.claimed('undelivered') = '{}', 'and another account is read from its beginning');
select is(pg_temp.known(array['flow-1', 'flow-2']), '{}'::text[], 'a flow id is the account''s own: the other one has stored none of them');
select is(pg_temp.store('flow-1', 'PHkvPg=='), 'stored', 'the same id from another account is another document');
select is((select string_agg(convert_from(source_bytes, 'UTF8'), ',' order by document_hash collate "C") from public.einvoice_deliveries
            where workspace_id = pg_temp.u(11) and flow_id = 'flow-1'),
  (select string_agg(x, ',' order by encode(sha256(convert_to(x, 'UTF8')), 'hex') collate "C") from unnest(array['<x/>', '<y/>']) x),
  'and both stand');
delete from public.einvoice_deliveries where document_hash = encode(sha256('<y/>'::bytea), 'hex');
select public.set_einvoice_receiving_v1(pg_temp.u(11), false);
select is(pg_temp.store('flow-5'), 'lease_lost', 'switched off in the middle of a round, nothing more is stored');
select is(pg_temp.claim(), 'none', 'and it is not read any more');
select pg_temp.switch_on(11);
select public.clear_einvoice_credentials(pg_temp.u(11));
select is((pg_temp.state()).receiving, false, 'clearing the connection turns receiving off');

-- ── one account, one business ──
-- Saves p_config for business 12, whose owner is signed in: 'saved', or the refusal's code, detail and words.
create or replace function pg_temp.save(p_config jsonb, p_ws int default 12) returns text language plpgsql as $f$
declare
  v_detail text;
begin
  perform public.set_einvoice_credentials(pg_temp.u(p_ws), p_config);
  return 'saved';
exception when sqlstate 'DKI15' then
  get stacked diagnostics v_detail = pg_exception_detail;
  return sqlstate || '|' || v_detail || '|' || sqlerrm;
end
$f$;
-- What business 12 has stored: its fields, and the names and values of its secrets.
create or replace function pg_temp.kept(p_ws int default 12) returns jsonb language sql as $f$
  select jsonb_build_array((select jsonb_build_array(c.provider, c.config) from public.einvoice_credentials c where c.workspace_id = pg_temp.u(p_ws)),
    (select jsonb_object_agg(split_part(v.name, ':', 3), v.decrypted_secret) from vault.decrypted_secrets v
      where v.name like 'einvoice:' || pg_temp.u(p_ws) || ':%'))
$f$;
create or replace function pg_temp.fields(p_more jsonb default '{}') returns jsonb language sql as $f$
  select '{"provider": "fr_pa", "base_url": "https://platform.example.test/flow", "token_url": "https://platform.example.test/token",
           "client_id": "account-one", "client_secret": "test-only"}'::jsonb || p_more
$f$;
select pg_temp.connect(11, 'account-one');
select is(pg_temp.save(pg_temp.fields('{"client_id": "account-one"}'), 11), 'saved', 'the business saves its own account again');
select pg_temp.as_user(3);
select set_config('t.taken', 'DKI15|account_taken|this account already serves another business', true);
select is(pg_temp.save(pg_temp.fields()), current_setting('t.taken'), 'another business with the same three keys is refused, and hears nothing of whose it is');
select is(pg_temp.kept(), '[null, null]'::jsonb, 'neither a secret nor a row was written');
select is(pg_temp.save(pg_temp.fields('{"base_url": " https://PLATFORM.example.test:443/flow// "}')), current_setting('t.taken'),
  'the case of the host and a slash at the end do not matter');
select is(pg_temp.save(pg_temp.fields('{"base_url": "https://platform.example.test/Flow"}')), 'saved', 'another path is another account');
select is(pg_temp.save(pg_temp.fields('{"client_secret": "a guess"}')), 'saved', 'a client id alone never meets the refusal');
select set_config('t.kept', pg_temp.kept()::text, true);
select is(pg_temp.save('{"client_secret": "test-only"}'), current_setting('t.taken'), 'what counts is the connection as it would be after the save');
select is(pg_temp.kept(), current_setting('t.kept')::jsonb, 'and what was stored stays as it was');
select is(pg_temp.save(pg_temp.fields('{"provider": "peppol"}')), 'saved', 'another kind of platform is not compared');
select is(pg_temp.save('{"provider": "fr_pa"}'), current_setting('t.taken'), 'until it becomes this one');
select is(pg_temp.save('{"provider": "fr_pa", "base_url": "https://other.example.test"}'), 'saved', 'at another address');
select is(pg_temp.save('{"base_url": "https://platform.example.test/flow"}'), 'saved', 'a move without the secret keeps none, so it names no account');
select is(pg_temp.kept() -> 1, 'null'::jsonb, 'and the secret is gone');
select ok((select position('pg_advisory_xact_lock' in prosrc) between 1 and position('einvoice_same_account' in prosrc) from pg_proc
            where oid = 'public.einvoice_require_own_account(uuid, text, jsonb)'::regprocedure),
  'a save holds the account before it looks who has it: of two at the same moment one waits for the other');

-- two businesses connected to one account before that was refused
update public.einvoice_credentials set config = config || jsonb_build_object('client_secret',
  public.einvoice_store_secret(workspace_id, 'client_secret', 'test-only')) where workspace_id = pg_temp.u(12);
select throws_ok($$select public.set_einvoice_receiving_v1(pg_temp.u(12), true)$$, 'DKI15', 'this account already serves another business',
  'receiving does not turn on for the second one');
select is(public.einvoice_receiving_v1(pg_temp.u(12)) ->> 'receiving', 'false', 'and stays off');
insert into public.einvoice_receive_states (workspace_id, receiving, receiving_since) values (pg_temp.u(12), true, now());
update public.einvoice_receive_states set receiving = true, receiving_since = now() - interval '1 day', last_attempt_at = now(),
  next_attempt_at = null where workspace_id = pg_temp.u(11);
select set_config('t.run', gen_random_uuid()::text, true);
select is(pg_temp.claim(current_setting('t.run')::uuid), '11', 'both have it on: the one that had it first is read');
select is(pg_temp.claim(current_setting('t.run')::uuid), 'none', 'and the other is passed over');
update public.einvoice_receive_states set receiving = false, lease_token = null, lease_until = null where workspace_id = pg_temp.u(11);
select is(pg_temp.claim(), '12', 'once the first has it off, the other is read');
select public.clear_einvoice_credentials(pg_temp.u(12));
select pg_temp.as_user(1);
select public.clear_einvoice_credentials(pg_temp.u(11));
select pg_temp.as_user(3);
select is(pg_temp.save(pg_temp.fields()), 'saved', 'an account nobody holds any more is free');
select public.clear_einvoice_credentials(pg_temp.u(12));
select pg_temp.as_user(1);

-- ── who reads the documents ──
create or replace function pg_temp.file_of(p_flow text) returns jsonb language sql as $f$
  select public.einvoice_delivery_file_v1((select id from public.einvoice_deliveries where flow_id = p_flow))
$f$;
-- What a role reads under row level security: the answer of one query, or the state of its refusal.
create or replace function pg_temp.read_as(p_role text, p_sql text) returns text language plpgsql as $f$
declare
  v_out text;
begin
  perform set_config('role', p_role, true);
  execute p_sql into v_out;
  perform set_config('role', 'none', true);
  return v_out;
exception when insufficient_privilege then
  perform set_config('role', 'none', true);
  return sqlstate;
end
$f$;
select is(pg_temp.file_of('flow-1'), '{"file_name": "a.xml", "file_type": "xml", "content_base64": "PHgvPg==", "source_xml": null}'::jsonb,
  'whoever sees the finances opens the original');
select is(pg_temp.file_of('flow-pdf'), '{"file_name": "c.pdf", "file_type": "pdf", "content_base64": "JVBERi0=", "source_xml": "<cii/>"}'::jsonb,
  'a PDF comes with the data found of it');
select is((select document_hash from public.einvoice_deliveries where flow_id = 'flow-pdf'), encode(sha256('%PDF-'::bytea), 'hex'),
  'and its hash is that of the PDF');
select is(pg_temp.file_of('flow-bare') - 'file_name' - 'file_type', '{"content_base64": "JVBERi0=", "source_xml": null}'::jsonb,
  'a PDF without data can still be opened');
select is(pg_temp.file_of('flow-2') ->> 'content_base64', null, 'a document without bytes says so');
select is(pg_temp.read_as('authenticated', 'select string_agg(flow_id, '','' order by flow_id collate "C") from public.einvoice_deliveries'),
  'flow-1,flow-2,flow-bare,flow-pdf', 'and reads the list');
select is(pg_temp.read_as('authenticated', 'select source_bytes from public.einvoice_deliveries limit 1'), '42501', 'but never the bytes from the table');
select is(pg_temp.read_as('authenticated', 'select source_xml from public.einvoice_deliveries limit 1'), '42501', 'nor the data of a PDF');
select is(pg_temp.read_as('authenticated', 'insert into public.einvoice_deliveries (workspace_id, provider, flow_id) values (gen_random_uuid(), ''fr_pa'', ''x'') returning flow_id'),
  '42501', 'and writes nothing');
select is(pg_temp.read_as('authenticated', 'select count(*) from public.einvoice_receive_states'), '42501', 'nor reads the job''s state');
select pg_temp.as_user(2);
select is(pg_temp.read_as('authenticated', 'select count(*) from public.einvoice_deliveries'), '0', 'a member without viewFinances sees no document');
select throws_ok($$select pg_temp.file_of('flow-1')$$, 'DKN01', 'unknown document', 'and opens none');
select pg_temp.as_user(3);
select is(pg_temp.read_as('authenticated', 'select count(*) from public.einvoice_deliveries'), '0', 'another business sees none');
select throws_ok($$select pg_temp.file_of('flow-1')$$, 'DKN01', 'unknown document', 'and opens none');
select throws_ok($$select public.einvoice_delivery_file_v1(gen_random_uuid())$$, 'DKN01', 'unknown document', 'an unknown id is refused in the same words');
select pg_temp.as_user(1, 'assistant');
select is(pg_temp.read_as('authenticated', 'select count(*) from public.einvoice_deliveries'), '0', 'an assistant sees none');
select throws_ok($$select pg_temp.file_of('flow-1')$$, 'DKN01', 'unknown document', 'and opens none');
select is(pg_temp.read_as('anon', 'select count(*) from public.einvoice_deliveries'), '42501', 'without an account nothing is read');

select is((select string_agg(p.proname, ',' order by p.proname collate "C") from pg_proc p
            where p.pronamespace = 'public'::regnamespace and p.proname like '%einvoice\_rec%' or p.proname = 'einvoice_delivery_file_v1'
              and p.pronamespace = 'public'::regnamespace),
  'einvoice_delivery_file_v1,einvoice_receive_claim_v1,einvoice_receive_finish_v1,einvoice_receive_known_v1,einvoice_receive_leased,einvoice_receive_obstacle,einvoice_receive_opening_v1,einvoice_receive_page_v1,einvoice_receive_store_v1,einvoice_receive_tick,einvoice_receiving_v1,set_einvoice_receiving_v1',
  'these are the functions of receiving');
select is((select string_agg(p.proname, ',' order by p.proname collate "C") from pg_proc p
            where p.pronamespace = 'public'::regnamespace and (p.proname like '%einvoice\_rec%' or p.proname = 'einvoice_delivery_file_v1')
              and has_function_privilege('authenticated', p.oid, 'execute')),
  'einvoice_delivery_file_v1,einvoice_receiving_v1,set_einvoice_receiving_v1', 'a signed-in person may call three of them');
select is((select count(*)::int from pg_proc p
            where p.pronamespace = 'public'::regnamespace and (p.proname like '%einvoice\_rec%' or p.proname = 'einvoice_delivery_file_v1')
              and has_function_privilege('anon', p.oid, 'execute')), 0, 'without an account none');

-- ── what the platform says later of a document it was sent ──
insert into public.invoice_transmissions (id, workspace_id, invoice_id, kind, provider, status, phase, environment, destination, external_id, receipt)
values (pg_temp.u(51), pg_temp.u(11), null, 'test', 'fr_pa', 'accepted', 'accepted', 'uat', 'government', 'FL-7', '{"flowId": "FL-7", "trackingId": "T"}');
create or replace function pg_temp.said(p_receipt jsonb, p_verdict jsonb default null) returns jsonb language plpgsql as $f$
begin
  perform public.record_einvoice_lookup_v1(pg_temp.u(51), null, 'FL-7', p_receipt, p_verdict, '');
  return (select receipt || jsonb_build_object('verdict', verdict) from public.invoice_transmissions where id = pg_temp.u(51));
end;
$f$;
select is(pg_temp.said('{"flowId": "other", "acknowledgement": {"status": "Pending"}}'),
  '{"flowId": "FL-7", "trackingId": "T", "acknowledgement": {"status": "Pending"}, "verdict": {}}'::jsonb,
  'the receipt of the upload stays, and what the platform says of the document stands beside it');
select is(pg_temp.said('{"flowId": "FL-7", "acknowledgement": {"status": "Ok"}}'),
  '{"flowId": "FL-7", "trackingId": "T", "acknowledgement": {"status": "Ok"}, "verdict": {}}'::jsonb,
  'its last word counts, and that it took the document is no verdict');
select is(pg_temp.said('{"flowId": "FL-7", "notifications": []}'),
  '{"flowId": "FL-7", "trackingId": "T", "acknowledgement": {"status": "Ok"}, "verdict": {}}'::jsonb,
  'an answer without such a word changes nothing');
select is(pg_temp.said('{"acknowledgement": {"status": "Error", "reasons": [{"reasonCode": "InvalidSchema"}]}}', '{"status": "rejected"}'),
  '{"flowId": "FL-7", "trackingId": "T", "acknowledgement": {"status": "Error", "reasons": [{"reasonCode": "InvalidSchema"}]},
    "verdict": {"status": "rejected"}}'::jsonb,
  'a refusal keeps its reasons');

-- ── the export and the end of a business ──
select pg_temp.as_user(1);
select is((select jsonb_array_length(t -> 'rows') || '|' || (t -> 'columns' ? 'document_hash') || '|' || (t -> 'columns' ? 'source_bytes')
                  || '|' || (t -> 'columns' ? 'source_xml')
             from jsonb_array_elements(public.export_workspace_records(pg_temp.u(11))) t where t ->> 'table' = 'einvoice_deliveries'),
  '4|true|false|false', 'the export carries the documents, without their bytes and without the data of a PDF');
-- the bytes as a table export would write them (hex), as the function takes them (base64), and as they read
select ok(e like '%flow-1%' and e not like '%source_bytes%' and e not like '%3c782f3e%' and e not like '%PHgvPg%' and e not like '%<x/>%'
          and e not like '%<cii/>%',
  'it names the document, and holds its bytes neither as a column nor as content')
  from (select t::text as e from jsonb_array_elements(public.export_workspace_records(pg_temp.u(11))) t
         where t ->> 'table' = 'einvoice_deliveries') x;
select is((select count(*)::int from jsonb_array_elements(public.export_workspace_records(pg_temp.u(11))) t
            where t ->> 'table' = 'einvoice_receive_states'), 0, 'and not the job''s state');
select is((select count(*)::int from public.einvoice_receive_states where workspace_id = pg_temp.u(13)), 0,
  'the owner''s other business receives nothing by itself');
-- a copy of the business, and a template made of it: neither takes a document or the job's state along
select pg_temp.connect(11, 'account-one');
select is(pg_temp.switch_on(11), 'on', 'the business receives again');
select set_config('t.twin', public.create_workspace_twin(pg_temp.u(11))::text, true),
       set_config('t.template', public.save_workspace_as_template(pg_temp.u(11), 'receive', 'Receive')::text, true);
select is((select count(*)::int from public.einvoice_deliveries where workspace_id = current_setting('t.twin')::uuid), 0,
  'einvoice_deliveries: no document stands in the copy');
select is((select count(*)::int from public.einvoice_receive_states where workspace_id = current_setting('t.twin')::uuid), 0,
  'einvoice_receive_states: the copy has no state');
select is(public.einvoice_receiving_v1(current_setting('t.twin')::uuid) ->> 'receiving', 'false', 'and does not receive');
select is((select count(*)::int from public.einvoice_credentials where workspace_id = current_setting('t.twin')::uuid), 0,
  'nor holds the connection');
select is((select count(*)::int from jsonb_array_elements(public.deployable_entities()) e, jsonb_array_elements_text(e -> 'tables') t(name)
            where t.name in ('einvoice_deliveries', 'einvoice_receive_states')), 0, 'neither table belongs to what is carried over');
select ok(not exists (select 1 from public.workspace_templates t, unnest(array['flow-1', 'einvoice_deliveries', 'einvoice_receive_states',
              (pg_temp.state()).account_hash]) word
            where t.id = current_setting('t.template')::uuid and position(word in t.configuration::text || t.floor_plan::text) > 0),
  'and the template names nothing of them');
-- one of them filed: the documents and the inbox they name go together
insert into public.einvoice_inbox (id, workspace_id, syntax, document_hash, source_xml, invoice_number, issue_date, currency,
                                   supplier_name, net_cents, tax_cents, gross_cents)
values (pg_temp.u(41), pg_temp.u(11), 'cii', repeat('a', 64), '<x/>', 'F-1', '2026-12-01', 'EUR', 'Supplier', 100, 20, 120);
update public.einvoice_deliveries set state = 'filed', inbox_id = pg_temp.u(41) where flow_id = 'flow-1';
alter table public.members disable trigger members_protect_last_owner;  -- the business goes with its last owner
delete from public.workspaces where id = pg_temp.u(11);
select is((select count(*)::int from public.einvoice_deliveries) + (select count(*)::int from public.einvoice_receive_states where workspace_id = pg_temp.u(11)), 0,
  'deleting the business deletes its documents and its state');

select * from finish();
rollback;
