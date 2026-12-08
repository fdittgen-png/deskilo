-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4734 (1128): a board without a keypad connects itself. The owner's code is bound to the board's id and the hash of
-- its secret; the board, presenting its secret, claims the newest code given for it and waits for approval, exactly as
-- a typed code would. Another board, a wrong secret, a malformed proof, another protocol, an expired, withdrawn or
-- spent code connect nothing, and every miss answers `none` alike; a wrong secret spends an attempt; a second ask
-- within two seconds is refused and spends nothing; the same board asking again after a restart is told where it
-- stands; the feature switched off is said. The board learns its purpose. Only the service role calls the function.
-- Rolled back.
begin;
select plan(19);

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
-- a secret of 32 bytes (64 hex), and the sha256 its QR names
create or replace function pg_temp.secret(n int) returns text language sql immutable as $f$
  select lpad(to_hex(n), 64, '0')
$f$;
create or replace function pg_temp.hash(n int) returns text language sql immutable as $f$
  select encode(extensions.digest(decode(pg_temp.secret(n), 'hex'), 'sha256'), 'hex')
$f$;
-- the owner's code for board p_device whose QR named the hash of secret p_secret
create or replace function pg_temp.code_for(p_device int, p_secret int) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format(
    'select public.till_terminal_code_create_v1(%L, %L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(401), pg_temp.u(p_device), 'ideaspark_st7789_v1', pg_temp.hash(p_secret)))
$f$;
-- what board p_device asks, presenting secret p_secret, under request p_req
create or replace function pg_temp.offer(p_device int, p_secret int, p_req int) returns jsonb language sql as $f$
  select public.till_terminal_claim_offered_v1(pg_temp.u(p_device), pg_temp.secret(p_secret), '1.0.3', 'v1', pg_temp.u(p_req))
$f$;
-- the two-second bound is checked once below; each other path starts with it cleared
create or replace function pg_temp.unpolled() returns void language sql as $f$
  update public.till_terminal_codes set offer_polled_at = null
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'tself-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags) values
  (pg_temp.u(101), 'Boards connect themselves', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "counterEmbeddedTerminal": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active');
insert into public.counter_tills (id, workspace_id, name, active) values
  (pg_temp.u(401), pg_temp.u(101), 'Front counter', true);

-- ── before any code, and malformed asks ──
select is(pg_temp.offer(501, 1, 601) ->> 'status', 'none', 'a board no code was given for is told none');
select is(public.till_terminal_claim_offered_v1(pg_temp.u(501), 'short', '1.0.3', 'v1', pg_temp.u(601)) ->> 'reason',
  'pair_proof_invalid', 'a malformed secret is refused');
select is(public.till_terminal_claim_offered_v1(pg_temp.u(501), pg_temp.secret(1), '1.0.3', 'v2', pg_temp.u(601)) ->> 'reason',
  'protocol_unsupported', 'a protocol the server does not speak is refused');

-- ── the owner's code for board 501, bound to the hash of secret 1 ──
select set_config('t.c1', pg_temp.code_for(501, 1), false);
select is(pg_temp.offer(509, 1, 602) ->> 'status', 'none', 'another board, even with the right secret, is told none');
select is(pg_temp.offer(501, 9, 603) ->> 'status', 'none', 'the board with another secret is told none, as for no code');
select is((select attempts_left from public.till_terminal_codes where id = (current_setting('t.c1')::jsonb ->> 'code_id')::uuid),
  4, 'and the wrong secret spends one attempt of the code');
select is(pg_temp.offer(501, 9, 604) ->> 'reason', 'rate_limited', 'a second ask within two seconds is refused');
select is((select attempts_left from public.till_terminal_codes where id = (current_setting('t.c1')::jsonb ->> 'code_id')::uuid),
  4, 'and spends nothing');

-- ── the board with its secret claims the code given for it ──
select pg_temp.unpolled();
select set_config('t.k1', pg_temp.offer(501, 1, 605)::text, false);
select is(current_setting('t.k1')::jsonb ->> 'status', 'pending_approval', 'the board with its own secret waits for approval');
select is((select (t.code_id = (current_setting('t.c1')::jsonb ->> 'code_id')::uuid) and t.secret_hash = pg_temp.hash(1)
             from public.till_terminals t where t.id = (current_setting('t.k1')::jsonb ->> 'terminal_id')::uuid),
  true, 'its board row names the code and the hash of its secret, never the secret');
select pg_temp.unpolled();
select is(pg_temp.offer(501, 1, 606) ->> 'terminal_id', current_setting('t.k1')::jsonb ->> 'terminal_id',
  'asking again after a restart, under another request, answers the same board');
select is(public.till_terminal_status_v1(pg_temp.u(501), pg_temp.secret(1)) ->> 'purpose', 'till',
  'the board learns its purpose: a till until the owner chooses otherwise');
select is(public.till_terminal_claim_v1(current_setting('t.c1')::jsonb ->> 'code', pg_temp.u(501), pg_temp.hash(1), '1.0.3', 'v1',
  pg_temp.u(607)) ->> 'reason', 'pair_used', 'the code it claimed cannot be typed again');

-- ── an expired, a withdrawn and a spent code connect nothing ──
select set_config('t.c2', pg_temp.code_for(502, 2), false);
update public.till_terminal_codes set expires_at = now() - interval '1 second' where id = (current_setting('t.c2')::jsonb ->> 'code_id')::uuid;
select is(pg_temp.offer(502, 2, 610) ->> 'status', 'none', 'an expired code connects nothing');
select set_config('t.c3', pg_temp.code_for(503, 3), false);
select pg_temp.run_as(pg_temp.u(1), format('select public.till_terminal_code_cancel_v1(%L)::text', current_setting('t.c3')::jsonb ->> 'code_id'));
select is(pg_temp.offer(503, 3, 611) ->> 'status', 'none', 'nor a withdrawn one');
select set_config('t.c4', pg_temp.code_for(504, 4), false);
update public.till_terminal_codes set attempts_left = 0 where id = (current_setting('t.c4')::jsonb ->> 'code_id')::uuid;
select is(pg_temp.offer(504, 4, 612) ->> 'status', 'none', 'nor one whose attempts are spent');

-- ── the till boards switched off ──
select set_config('t.c5', pg_temp.code_for(505, 5), false);
update public.workspaces set feature_flags = feature_flags || '{"counterEmbeddedTerminal": false}' where id = pg_temp.u(101);
select is(pg_temp.offer(505, 5, 613) ->> 'reason', 'feature_off', 'with the till boards off, the board is told so');
update public.workspaces set feature_flags = feature_flags || '{"counterEmbeddedTerminal": true}' where id = pg_temp.u(101);

-- ── only the service role asks ──
select is(has_function_privilege('anon', 'public.till_terminal_claim_offered_v1(uuid,text,text,text,uuid)', 'execute'), false,
  'an anonymous caller cannot ask');
select is(has_function_privilege('authenticated', 'public.till_terminal_claim_offered_v1(uuid,text,text,text,uuid)', 'execute'), false,
  'nor a signed-in one');

select * from finish();
rollback;
