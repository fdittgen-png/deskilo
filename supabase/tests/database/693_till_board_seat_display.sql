-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4473 (1093): a till board may be a seat display of one place. The owner binds it; the board reads the place's
-- name, the booking that holds it now and the next one today, as local times, and never who booked. A booking of the
-- desk that holds the seat holds it too; a cancelled booking does not. A place of another business, a non-owner, a
-- till or price tag reading a place, another board's secret and a removed board are refused, and no client role
-- calls the board's read. Rolled back.
begin;
select plan(14);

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
create or replace function pg_temp.secret(n int) returns text language sql immutable as $f$
  select lpad(to_hex(n), 64, '0')
$f$;
create or replace function pg_temp.sha(n int) returns text language sql immutable as $f$
  select encode(extensions.digest(decode(pg_temp.secret(n), 'hex'), 'sha256'), 'hex')
$f$;
create or replace function pg_temp.bind(p_user int, p_terminal int, p_kind text, p_place int) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.till_terminal_place_set_v1(%L, %L, %L)::text',
    pg_temp.u(p_terminal), p_kind, pg_temp.u(p_place)))
$f$;
create or replace function pg_temp.seat(p_device int, p_secret int) returns jsonb language sql as $f$
  select public.till_terminal_seat_v1(pg_temp.u(p_device), pg_temp.secret(p_secret))
$f$;
-- a local time of the business, as the board shows it
create or replace function pg_temp.hm(p timestamptz) returns text language sql stable as $f$
  select to_char(p at time zone (select timezone from public.workspaces where id = pg_temp.u(101)), 'HH24:MI')
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'tseat-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 2) n;
-- the business's clock stands near midday, so the bookings below all fall on its today
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags)
select pg_temp.u(101), 'Seat displays', 'FR', 'EUR',
       'Etc/GMT' || case when h >= 12 then '+' || (h - 12) else (h - 12)::text end, pg_temp.u(1), 'vat_registered',
       '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "counterEmbeddedTerminal": true}'
  from (select extract(hour from now() at time zone 'UTC')::int h) x;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags)
values (pg_temp.u(102), 'Seat displays elsewhere', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active');   -- an admin, not the owner
insert into public.levels (id, workspace_id, name, sort_order, kind) values
  (pg_temp.u(301), pg_temp.u(101), 'Ground', 0, 'own'),
  (pg_temp.u(302), pg_temp.u(102), 'Elsewhere', 0, 'own');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  (pg_temp.u(311), pg_temp.u(101), pg_temp.u(301), 'Open space', 0, 0, 10, 10),
  (pg_temp.u(312), pg_temp.u(102), pg_temp.u(302), 'Their room', 0, 0, 10, 10);
insert into public.desks (id, workspace_id, office_id, name, x, y, w, h) values
  (pg_temp.u(321), pg_temp.u(101), pg_temp.u(311), 'D1', 0, 0, 2, 1);
insert into public.seats (id, workspace_id, desk_id, name, x, y) values
  (pg_temp.u(331), pg_temp.u(101), pg_temp.u(321), 'Window seat', 0, 0);
insert into public.counter_tills (id, workspace_id, name, active) values (pg_temp.u(401), pg_temp.u(101), 'Front counter', true);
insert into public.till_terminals (id, workspace_id, till_id, device_id, board_profile, fingerprint, firmware, protocol, secret_hash, status, approved_at)
values (pg_temp.u(601), pg_temp.u(101), pg_temp.u(401), pg_temp.u(501), 'ideaspark_st7789_v1', 'AB12-CD34', '1.0.4', 'v1', pg_temp.sha(1), 'paired', now()),
       (pg_temp.u(602), pg_temp.u(101), pg_temp.u(401), pg_temp.u(502), 'lcdwiki_e32r40t_v1', 'AB12-CD35', '1.0.4', 'v1', pg_temp.sha(2), 'paired', now());

select is(pg_temp.bind(1, 601, 'seat', 331), 'true', 'the owner makes a board the display of a seat');
select is(pg_temp.seat(501, 1), jsonb_build_object('ok', true, 'now', null, 'next', null,
  'place', jsonb_build_object('kind', 'seat', 'id', pg_temp.u(331), 'name', 'Window seat', 'workspace_id', pg_temp.u(101))),
  'a free seat: its name and code, nothing booked');

insert into public.reservations (id, workspace_id, member_id, seat_id, desk_id, starts_at, ends_at, status, space_label) values
  (pg_temp.u(701), pg_temp.u(101), pg_temp.u(201), pg_temp.u(331), null, now() - interval '30 minutes', now() + interval '30 minutes', 'checked_in', 'Window seat'),
  (pg_temp.u(702), pg_temp.u(101), pg_temp.u(201), null, pg_temp.u(321), now() + interval '60 minutes', now() + interval '90 minutes', 'reserved', 'D1'),
  (pg_temp.u(703), pg_temp.u(101), pg_temp.u(201), pg_temp.u(331), null, now() + interval '40 minutes', now() + interval '50 minutes', 'cancelled', 'Window seat');

select is(pg_temp.seat(501, 1) -> 'now', jsonb_build_object('from', pg_temp.hm(now() - interval '30 minutes'), 'to', pg_temp.hm(now() + interval '30 minutes')),
  'taken: the booking that holds it now, as local times');
select is(pg_temp.seat(501, 1) -> 'next', jsonb_build_object('from', pg_temp.hm(now() + interval '60 minutes'), 'to', pg_temp.hm(now() + interval '90 minutes')),
  'the next booking holds its desk, so it holds the seat; the cancelled one is not shown');
select ok(not (pg_temp.seat(501, 1)::text ~ (pg_temp.u(201)::text || '|' || pg_temp.u(1)::text || '|tseat')),
  'the answer names no member and no person');
update public.reservations set status = 'cancelled' where id = pg_temp.u(701);
select is(pg_temp.seat(501, 1) -> 'now', 'null'::jsonb, 'a cancelled booking frees the seat at the next read');

select is(pg_temp.bind(1, 601, 'office', 312), 'ERR DKL02', 'a place of another business is refused');
select is(pg_temp.bind(2, 601, 'desk', 321), 'ERR DKN01', 'an admin who is not the owner binds no place');
select is(pg_temp.seat(502, 2) ->> 'reason', 'purpose_other', 'a till board reads no place');
select is(pg_temp.seat(501, 2) ->> 'reason', 'pair_proof_invalid', 'another board''s secret reads nothing');
select set_config('t.till', pg_temp.run_as(pg_temp.u(1), format('select public.till_terminal_purpose_set_v1(%L, ''till'', null)::text', pg_temp.u(601))), false);
select is(current_setting('t.till') || (select coalesce(place_kind, '-') from public.till_terminals where id = pg_temp.u(601)),
  'true-', 'made a till again, the board shows no place');
select is(pg_temp.bind(1, 601, 'seat', 331), 'true', 'bound again');
update public.till_terminals set status = 'revoked', revoked_at = now(), approved_at = null where id = pg_temp.u(601);
select is(pg_temp.seat(501, 1) ->> 'reason', 'device_revoked', 'a removed display reads nothing');
select ok(not has_function_privilege('authenticated', 'public.till_terminal_seat_v1(uuid, text)', 'execute')
      and not has_function_privilege('anon', 'public.till_terminal_seat_v1(uuid, text)', 'execute'),
  'no client role calls the board''s read');

select * from finish();
rollback;
