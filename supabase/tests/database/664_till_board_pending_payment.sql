-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4455 (1061) terminal_pending_record_guard: a till board reports the payment it keeps, proving its secret; a report
-- without the proof, or of no payment's shape, changes nothing; the same request keeps since when; the owner's list
-- shows it; a code that would connect the board to another till is refused while it keeps one, the same till is not;
-- a code of another business is refused too, and a code given before the report is not claimed; once the board
-- reports none, the other till is allowed; another device naming the same id with its own secret blocks nothing.
-- Rolled back.
begin;
select plan(13);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.run_as(p_user uuid, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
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
create or replace function pg_temp.code_for(p_till int) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format(
    'select public.till_terminal_code_create_v1(%L, %L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_till), pg_temp.u(601), 'lcdwiki_e32r40t_v1',
    encode(extensions.digest(decode(repeat('b', 64), 'hex'), 'sha256'), 'hex')))
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'tboardpend-1@deskilo.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags) values
  (pg_temp.u(101), 'Till boards pending', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "counterEmbeddedTerminal": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active');
insert into public.counter_tills (id, workspace_id, name, active) values
  (pg_temp.u(401), pg_temp.u(101), 'Front counter', true),
  (pg_temp.u(402), pg_temp.u(101), 'Terrace', true);
-- another business, whose owner holds the same board
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(2), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'tboardpend-2@deskilo.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags) values
  (pg_temp.u(102), 'Till boards elsewhere', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(2), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "counterEmbeddedTerminal": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(202), pg_temp.u(102), pg_temp.u(2), true, true, 'active');
insert into public.counter_tills (id, workspace_id, name, active) values (pg_temp.u(403), pg_temp.u(102), 'Elsewhere', true);
-- a paired board of the front counter; its secret is 64 times 'b', the server keeps its sha256
insert into public.till_terminals (id, workspace_id, till_id, device_id, board_profile, fingerprint, firmware, protocol,
                                   secret_hash, status, approved_at)
values (pg_temp.u(501), pg_temp.u(101), pg_temp.u(401), pg_temp.u(601), 'lcdwiki_e32r40t_v1', 'AB12-CD34', '1.0.4', 'v1',
        encode(extensions.digest(decode(repeat('b', 64), 'hex'), 'sha256'), 'hex'), 'paired', now());

select set_config('t.pay', jsonb_build_object('request_id', pg_temp.u(701), 'receipt_id', pg_temp.u(801),
                                              'amount_minor', '1250', 'currency', 'EUR')::text, false);

select is(public.till_terminal_pending_report_v1(pg_temp.u(601), repeat('c', 64), current_setting('t.pay')::jsonb) ->> 'reason',
  'pair_proof_invalid', 'a report without the board''s secret is refused');
select is(public.till_terminal_pending_report_v1(pg_temp.u(601), repeat('b', 64), '{"request_id": "x", "amount_minor": 12.5}') ->> 'reason',
  'protocol_unsupported', 'a report of no payment''s shape is refused');
select is((select pending_payment from public.till_terminals where id = pg_temp.u(501)), null,
  'and neither changed anything');
-- a code given for the terrace before the board reports its payment
select set_config('t.early', pg_temp.code_for(402)::jsonb ->> 'code', false);
select is(public.till_terminal_pending_report_v1(pg_temp.u(601), repeat('b', 64), current_setting('t.pay')::jsonb) ->> 'ok',
  'true', 'the board reports the payment it keeps');

update public.till_terminals set pending_since = now() - interval '1 hour' where id = pg_temp.u(501);
select public.till_terminal_pending_report_v1(pg_temp.u(601), repeat('b', 64), current_setting('t.pay')::jsonb);
select ok((select pending_since < now() - interval '50 minutes' from public.till_terminals where id = pg_temp.u(501)),
  'the same request reported again keeps since when');

select is(pg_temp.run_as(pg_temp.u(1), format('select (public.till_terminals_v1(%L) -> 0 -> ''pending'' ->> ''amount_minor'')', pg_temp.u(101))),
  '1250', 'the owner''s list shows the payment the board keeps');

select is(pg_temp.code_for(402), 'ERR DKL02', 'a code connecting the board to another till is refused while it keeps a payment');
select is(pg_temp.run_as(pg_temp.u(2), format('select public.till_terminal_code_create_v1(%L, %L, %L, %L, %L)::text',
  pg_temp.u(102), pg_temp.u(403), pg_temp.u(601), 'lcdwiki_e32r40t_v1',
  encode(extensions.digest(decode(repeat('b', 64), 'hex'), 'sha256'), 'hex'))), 'ERR DKL02',
  'nor is one of another business while it keeps a payment');
select is(public.till_terminal_claim_v1(current_setting('t.early'), pg_temp.u(601), encode(extensions.digest(decode(repeat('b', 64), 'hex'), 'sha256'), 'hex'), '1.0.4', 'v1', pg_temp.u(901)) ->> 'reason',
  'pending_payment', 'a code given before the report connects the board to no other till');
select ok(pg_temp.code_for(401) like '{%', 'a code for its own till is not');

select is(public.till_terminal_pending_report_v1(pg_temp.u(601), repeat('b', 64), null) ->> 'ok', 'true',
  'the board reports it keeps none');
-- another device naming the same id in another business, with its own secret, keeping a payment of its own
insert into public.till_terminals (id, workspace_id, till_id, device_id, board_profile, fingerprint, firmware, protocol,
                                   secret_hash, status, approved_at, pending_payment, pending_since)
values (pg_temp.u(502), pg_temp.u(102), pg_temp.u(403), pg_temp.u(601), 'lcdwiki_e32r40t_v1', 'EF56-AB12', '1.0.4', 'v1',
        encode(extensions.digest(decode(repeat('c', 64), 'hex'), 'sha256'), 'hex'), 'paired', now(),
        current_setting('t.pay')::jsonb, now());
select ok(pg_temp.code_for(402) like '{%' and (select pending_since is null from public.till_terminals where id = pg_temp.u(501)),
  'then another till is allowed, and since when is gone');
select ok(pg_temp.run_as(pg_temp.u(2), format('select public.till_terminal_code_create_v1(%L, %L, %L, %L, %L)::text',
  pg_temp.u(102), pg_temp.u(403), pg_temp.u(601), 'lcdwiki_e32r40t_v1',
  encode(extensions.digest(decode(repeat('b', 64), 'hex'), 'sha256'), 'hex'))) like '{%',
  'a device naming the board''s id with another secret blocks nothing: the board is its id and its secret');

select * from finish();
rollback;
