-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4761 (1138): a till board may be the kiosk of one level. The owner binds it; the board reads the level's places
-- (rooms and desks booked as a whole, then seats), each Free or Taken with the booking's local times and the next one
-- today, and never who booked. A booking of the desk that holds a seat holds it; a booking of the level holds every
-- place; a cancelled booking holds nothing. Another business's level, a non-owner, a board keeping a payment, a till
-- reading a level, another board's secret and a removed board are refused, and no client role calls the read.
-- Rolled back.
begin;
select plan(16);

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
create or replace function pg_temp.bind(p_user int, p_terminal int, p_level int) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.till_terminal_kiosk_set_v1(%L, %L)::text',
    pg_temp.u(p_terminal), pg_temp.u(p_level)))
$f$;
create or replace function pg_temp.kiosk(p_device int, p_secret int) returns jsonb language sql as $f$
  select public.till_terminal_kiosk_v1(pg_temp.u(p_device), pg_temp.secret(p_secret))
$f$;
-- one place of the answer, by name
create or replace function pg_temp.place(p jsonb, p_name text) returns jsonb language sql immutable as $f$
  select e from jsonb_array_elements(p -> 'places') e where e ->> 'name' = p_name
$f$;
-- a local time of the business, as the board shows it
create or replace function pg_temp.hm(p timestamptz) returns text language sql stable as $f$
  select to_char(p at time zone (select timezone from public.workspaces where id = pg_temp.u(101)), 'HH24:MI')
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'tkiosk-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 2) n;
-- the business's clock stands near midday, so the bookings below all fall on its today
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags)
select pg_temp.u(101), 'Kiosks', 'FR', 'EUR',
       'Etc/GMT' || case when h >= 12 then '+' || (h - 12) else (h - 12)::text end, pg_temp.u(1), 'vat_registered',
       '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "counterEmbeddedTerminal": true}'
  from (select extract(hour from now() at time zone 'UTC')::int h) x;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags)
values (pg_temp.u(102), 'Kiosks elsewhere', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active');   -- an admin, not the owner
insert into public.levels (id, workspace_id, name, sort_order, kind) values
  (pg_temp.u(301), pg_temp.u(101), 'Ground', 0, 'own'),
  (pg_temp.u(303), pg_temp.u(101), 'First', 1, 'own'),
  (pg_temp.u(302), pg_temp.u(102), 'Elsewhere', 0, 'own');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h, bookable_as_whole) values
  (pg_temp.u(311), pg_temp.u(101), pg_temp.u(301), 'Open space', 0, 0, 10, 10, false),
  (pg_temp.u(313), pg_temp.u(101), pg_temp.u(301), 'Meeting room', 0, 0, 4, 4, true),
  (pg_temp.u(314), pg_temp.u(101), pg_temp.u(303), 'Upstairs', 0, 0, 4, 4, true),
  (pg_temp.u(312), pg_temp.u(102), pg_temp.u(302), 'Their room', 0, 0, 10, 10, true);
insert into public.desks (id, workspace_id, office_id, name, x, y, w, h) values
  (pg_temp.u(321), pg_temp.u(101), pg_temp.u(311), 'D1', 0, 0, 2, 1);
insert into public.seats (id, workspace_id, desk_id, name, x, y) values
  (pg_temp.u(331), pg_temp.u(101), pg_temp.u(321), 'Window seat', 0, 0),
  (pg_temp.u(332), pg_temp.u(101), pg_temp.u(321), 'Aisle seat', 1, 0);
insert into public.counter_tills (id, workspace_id, name, active) values (pg_temp.u(401), pg_temp.u(101), 'Front counter', true);
insert into public.till_terminals (id, workspace_id, till_id, device_id, board_profile, fingerprint, firmware, protocol, secret_hash, status, approved_at)
values (pg_temp.u(601), pg_temp.u(101), pg_temp.u(401), pg_temp.u(501), 'elecrow_p4_101_v1', 'AB12-CD34', '1.0.4', 'v1', pg_temp.sha(1), 'paired', now()),
       (pg_temp.u(602), pg_temp.u(101), pg_temp.u(401), pg_temp.u(502), 'lcdwiki_e32r40t_v1', 'AB12-CD35', '1.0.4', 'v1', pg_temp.sha(2), 'paired', now());

select is(pg_temp.bind(1, 601, 301), 'true', 'the owner makes a board the kiosk of a level');
select is(pg_temp.kiosk(501, 1) - 'places', jsonb_build_object('ok', true, 'more', false,
  'level', jsonb_build_object('id', pg_temp.u(301), 'name', 'Ground', 'workspace_id', pg_temp.u(101))),
  'the kiosk reads its level''s name and code');
select is((select jsonb_agg(e ->> 'kind' || ':' || (e ->> 'name')) from jsonb_array_elements(pg_temp.kiosk(501, 1) -> 'places') e),
  '["office:Meeting room", "seat:Aisle seat", "seat:Window seat"]'::jsonb,
  'its places: the room booked as a whole, then the seats by name; not a room or desk only its seats are booked in, not another level''s');
select is(pg_temp.place(pg_temp.kiosk(501, 1), 'Window seat') - 'id', jsonb_build_object('kind', 'seat', 'name', 'Window seat', 'now', null, 'next', null),
  'a free seat: nothing booked');

insert into public.reservations (id, workspace_id, member_id, seat_id, desk_id, starts_at, ends_at, status, space_label) values
  (pg_temp.u(701), pg_temp.u(101), pg_temp.u(201), pg_temp.u(331), null, now() - interval '30 minutes', now() + interval '30 minutes', 'checked_in', 'Window seat'),
  (pg_temp.u(702), pg_temp.u(101), pg_temp.u(201), null, pg_temp.u(321), now() + interval '60 minutes', now() + interval '90 minutes', 'reserved', 'D1'),
  (pg_temp.u(703), pg_temp.u(101), pg_temp.u(201), pg_temp.u(332), null, now() - interval '10 minutes', now() + interval '50 minutes', 'cancelled', 'Aisle seat');

select is(pg_temp.place(pg_temp.kiosk(501, 1), 'Window seat') -> 'now',
  jsonb_build_object('from', pg_temp.hm(now() - interval '30 minutes'), 'to', pg_temp.hm(now() + interval '30 minutes')),
  'taken: the booking that holds it now, as local times');
select is(pg_temp.place(pg_temp.kiosk(501, 1), 'Aisle seat') -> 'next',
  jsonb_build_object('from', pg_temp.hm(now() + interval '60 minutes'), 'to', pg_temp.hm(now() + interval '90 minutes')),
  'the booking of its desk holds the seat next');
select is(pg_temp.place(pg_temp.kiosk(501, 1), 'Aisle seat') -> 'now', 'null'::jsonb, 'a cancelled booking holds nothing');
select is(pg_temp.place(pg_temp.kiosk(501, 1), 'Meeting room') -> 'now', 'null'::jsonb, 'a seat booked elsewhere on the level leaves the room free');
select ok(not (pg_temp.kiosk(501, 1)::text ~ (pg_temp.u(201)::text || '|' || pg_temp.u(1)::text || '|tkiosk|' || pg_temp.u(701)::text)),
  'the answer names no member, no person and no booking');

select is(pg_temp.bind(1, 601, 302), 'ERR DKL02', 'a level of another business is refused');
select is(pg_temp.bind(2, 601, 303), 'ERR DKN01', 'an admin who is not the owner binds no kiosk');
update public.till_terminals set pending_payment = '{"amount_minor": 100}'::jsonb, pending_since = now() where id = pg_temp.u(602);
select is(pg_temp.bind(1, 602, 301), 'ERR DKL02', 'a board keeping a payment stays a till');
select is(pg_temp.kiosk(502, 2) ->> 'reason', 'purpose_other', 'a till board reads no level');
select is(pg_temp.kiosk(501, 2) ->> 'reason', 'pair_proof_invalid', 'another board''s secret reads nothing');
update public.till_terminals set status = 'revoked', revoked_at = now(), approved_at = null where id = pg_temp.u(601);
select is(pg_temp.kiosk(501, 1) ->> 'reason', 'device_revoked', 'a removed kiosk reads nothing');
select ok(not has_function_privilege('authenticated', 'public.till_terminal_kiosk_v1(uuid, text)', 'execute')
      and not has_function_privilege('anon', 'public.till_terminal_kiosk_v1(uuid, text)', 'execute'),
  'no client role calls the board''s read');

select * from finish();
rollback;
