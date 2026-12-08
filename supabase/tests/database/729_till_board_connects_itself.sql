-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4734 (1128): a board without a keypad connects itself. The owner's code is bound to the board's id, the hash of its
-- secret and the value its QR showed; the board, presenting its secret and that value, claims the code and waits for
-- approval, exactly as a typed code would. Another board, a wrong secret, an older QR's value, a code made without a
-- value, malformed proofs, another protocol, an expired, withdrawn or spent code connect nothing, all alike `none`, and
-- a request that proves nothing changes nothing. A connected board is told where it stands and is not moved by a newer
-- code of another business; codes open in two businesses claim nothing; the feature switched off is said. The board
-- learns its purpose. Only the service role calls the function. Rolled back.
begin;
select plan(24);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.run_as(p_user uuid, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims',
    jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    v := 'ERR ' || sqlstate;
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
-- a secret of 32 bytes (64 hex) and the sha256 its QR names; a QR's value of 16 bytes (32 hex)
create or replace function pg_temp.secret(n int) returns text language sql immutable as $f$
  select lpad(to_hex(n), 64, '0')
$f$;
create or replace function pg_temp.hash(n int) returns text language sql immutable as $f$
  select encode(extensions.digest(decode(pg_temp.secret(n), 'hex'), 'sha256'), 'hex')
$f$;
create or replace function pg_temp.nonce(n int) returns text language sql immutable as $f$
  select lpad(to_hex(1000 + n), 32, '0')
$f$;
-- owner p_owner's code for board p_device whose QR named the hash of secret p_secret and value p_nonce (none: null)
create or replace function pg_temp.code_for(p_owner int, p_device int, p_secret int, p_nonce int) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_owner), format(
    'select public.till_terminal_code_create_v1(%L, %L, %L, %L, %L, %L)::text',
    pg_temp.u(100 + p_owner), pg_temp.u(400 + p_owner), pg_temp.u(p_device), 'ideaspark_st7789_v1', pg_temp.hash(p_secret),
    case when p_nonce is null then null else pg_temp.nonce(p_nonce) end))
$f$;
-- what board p_device asks, presenting secret p_secret and value p_nonce, under request p_req
create or replace function pg_temp.offer(p_device int, p_secret int, p_nonce int, p_req int) returns jsonb language sql as $f$
  select public.till_terminal_claim_offered_v1(pg_temp.u(p_device), pg_temp.secret(p_secret), pg_temp.nonce(p_nonce),
    '1.0.3', 'v1', pg_temp.u(p_req))
$f$;
create or replace function pg_temp.attempts(p_code text) returns int language sql as $f$
  select attempts_left from public.till_terminal_codes where id = (p_code::jsonb ->> 'code_id')::uuid
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'tself-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 2) n;
-- business 101 of owner 1 and business 102 of owner 2, each with an active till (401, 402)
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags) values
  (pg_temp.u(101), 'Boards connect themselves', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "counterEmbeddedTerminal": true}'),
  (pg_temp.u(102), 'Another business', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(2), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "counterEmbeddedTerminal": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(102), pg_temp.u(2), true, true, 'active');
insert into public.counter_tills (id, workspace_id, name, active) values
  (pg_temp.u(401), pg_temp.u(101), 'Front counter', true),
  (pg_temp.u(402), pg_temp.u(102), 'Counter', true);

-- ── before any code, and malformed asks ──
select is(pg_temp.offer(501, 1, 1, 601) ->> 'status', 'none', 'a board no code was given for is told none');
select is(public.till_terminal_claim_offered_v1(pg_temp.u(501), 'short', pg_temp.nonce(1), '1.0.3', 'v1', pg_temp.u(601)) ->> 'reason',
  'pair_proof_invalid', 'a malformed secret is refused');
select is(public.till_terminal_claim_offered_v1(pg_temp.u(501), pg_temp.secret(1), 'short', '1.0.3', 'v1', pg_temp.u(601)) ->> 'reason',
  'pair_proof_invalid', 'and a malformed QR value');
select is(public.till_terminal_claim_offered_v1(pg_temp.u(501), pg_temp.secret(1), pg_temp.nonce(1), '1.0.3', 'v2', pg_temp.u(601)) ->> 'reason',
  'protocol_unsupported', 'a protocol the server does not speak is refused');

-- ── owner 1's code for board 501, from its QR: the hash of secret 1 and value 1 ──
select set_config('t.c1', pg_temp.code_for(1, 501, 1, 1), false);
select is(pg_temp.offer(509, 1, 1, 602) ->> 'status', 'none', 'another board, even with the right secret and value, is told none');
select is(pg_temp.offer(501, 9, 1, 603) ->> 'status', 'none', 'the board with another secret is told none, as for no code');
select is(pg_temp.offer(501, 1, 7, 604) ->> 'status', 'none', 'and with the value of an older QR');
select is(pg_temp.attempts(current_setting('t.c1')), 5, 'a request that proves nothing spends nothing of the code');

-- ── the board with its secret and its current value claims it ──
select set_config('t.k1', pg_temp.offer(501, 1, 1, 605)::text, false);
select is(current_setting('t.k1')::jsonb ->> 'status', 'pending_approval', 'the board with its own secret and value waits for approval');
select is((select (t.code_id = (current_setting('t.c1')::jsonb ->> 'code_id')::uuid) and t.secret_hash = pg_temp.hash(1)
             and t.workspace_id = pg_temp.u(101)
             from public.till_terminals t where t.id = (current_setting('t.k1')::jsonb ->> 'terminal_id')::uuid),
  true, 'its board row names the code, the business and the hash of its secret, never the secret');
select is(pg_temp.offer(501, 1, 2, 606) ->> 'terminal_id', current_setting('t.k1')::jsonb ->> 'terminal_id',
  'asking again after a restart, with a new value and request, answers the same board');
select is(public.till_terminal_status_v1(pg_temp.u(501), pg_temp.secret(1)) ->> 'purpose', 'till',
  'the board learns its purpose: a till until the owner chooses otherwise');
select is(public.till_terminal_claim_v1(current_setting('t.c1')::jsonb ->> 'code', pg_temp.u(501), pg_temp.hash(1), '1.0.3', 'v1',
  pg_temp.u(607)) ->> 'reason', 'pair_used', 'the code it claimed cannot be typed again');

-- ── a connected board is not moved by a newer code of another business ──
select set_config('t.c2', pg_temp.code_for(2, 501, 1, 3), false);
select is(pg_temp.offer(501, 1, 3, 608) ->> 'terminal_id', current_setting('t.k1')::jsonb ->> 'terminal_id',
  'another business''s newer code, from a QR of the same board, does not move it');
select is((select count(*)::int from public.till_terminals where device_id = pg_temp.u(501) and workspace_id = pg_temp.u(102)),
  0, 'the other business holds no board');

-- ── codes open for one board in two businesses claim nothing ──
select set_config('t.c3', pg_temp.code_for(1, 503, 3, 4), false);
select set_config('t.c3b', pg_temp.code_for(2, 503, 3, 4), false);
select is(pg_temp.offer(503, 3, 4, 609) ->> 'status', 'none', 'with codes open in two businesses the board claims neither');

-- ── a code made without a value is typed only ──
select set_config('t.c4', pg_temp.code_for(1, 504, 4, null), false);
select is(pg_temp.offer(504, 4, 5, 610) ->> 'status', 'none', 'a code made without a QR value is not claimed by asking');

-- ── an expired, a withdrawn and a spent code connect nothing ──
select set_config('t.c5', pg_temp.code_for(1, 505, 5, 6), false);
update public.till_terminal_codes set expires_at = now() - interval '1 second' where id = (current_setting('t.c5')::jsonb ->> 'code_id')::uuid;
select is(pg_temp.offer(505, 5, 6, 611) ->> 'status', 'none', 'an expired code connects nothing');
select set_config('t.c6', pg_temp.code_for(1, 506, 6, 7), false);
select pg_temp.run_as(pg_temp.u(1), format('select public.till_terminal_code_cancel_v1(%L)::text', current_setting('t.c6')::jsonb ->> 'code_id'));
select is(pg_temp.offer(506, 6, 7, 612) ->> 'status', 'none', 'nor a withdrawn one');
select set_config('t.c7', pg_temp.code_for(1, 507, 7, 8), false);
update public.till_terminal_codes set attempts_left = 0 where id = (current_setting('t.c7')::jsonb ->> 'code_id')::uuid;
select is(pg_temp.offer(507, 7, 8, 613) ->> 'status', 'none', 'nor one whose attempts are spent');

-- ── the till boards switched off ──
select set_config('t.c8', pg_temp.code_for(1, 508, 8, 9), false);
update public.workspaces set feature_flags = feature_flags || '{"counterEmbeddedTerminal": false}' where id = pg_temp.u(101);
select is(pg_temp.offer(508, 8, 9, 614) ->> 'reason', 'feature_off', 'with the till boards off, the board is told so');
update public.workspaces set feature_flags = feature_flags || '{"counterEmbeddedTerminal": true}' where id = pg_temp.u(101);

-- ── the code keeps the QR value's hash, never the value; only the service role asks ──
select is((select offer_nonce_hash from public.till_terminal_codes where id = (current_setting('t.c1')::jsonb ->> 'code_id')::uuid),
  encode(extensions.digest(decode(pg_temp.nonce(1), 'hex'), 'sha256'), 'hex'), 'the code keeps the hash of the QR''s value');
select is(has_function_privilege('anon', 'public.till_terminal_claim_offered_v1(uuid,text,text,text,text,uuid)', 'execute'), false,
  'an anonymous caller cannot ask');
select is(has_function_privilege('authenticated', 'public.till_terminal_claim_offered_v1(uuid,text,text,text,text,uuid)', 'execute'), false,
  'nor a signed-in one');

select * from finish();
rollback;
