-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4690 step 1: a class room is a place, and a class and a booking of that place never meet. A room placed at an office
-- refuses a class while a seat below it is booked (DKO15); a booking of the office, of the level above it or of a seat
-- below it is refused while the class holds the room (DKK37), and a seat of another office is not. A class's buffers count
-- on both sides. A cancelled booking frees the slot. A room on a table meets a booking of that table; a room on an
-- office meets a booking of the office itself and of its level. A room without a place is not guarded, and a room is
-- given a place only of its own business (since 1117 also while its classes meet bookings there: 719 lists them). The timetable skips an
-- occurrence that meets a booking and says so, never double-booking. The upgrade of 1105 over rooms in the shape before it
-- (a seat link of the room's own business, one to no seat of the business, none) gives the place where the seat is the
-- business's and keeps every seat link as typed; the block between the UPGRADE markers is 1105's own text, run under
-- 1105's shape (a room is never a seat since 1112, whose upgrade 714 proves). Rolled back.
begin;
select plan(27);

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select ('00000000-0000-4000-8000-00004690f00' || n)::uuid, '00000000-0000-0000-0000-000000000000', 'authenticated',
       'authenticated', 'room4690-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 4) n;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-00004690f001","role":"authenticated"}', true);
set local role authenticated;
select set_config('t.ws', public.create_workspace('Shared rooms', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null)::text, true);
reset role;
update public.workspaces set feature_flags = coalesce(feature_flags, '{}'::jsonb) || '{"services": true, "sessions": true}'
 where id = current_setting('t.ws')::uuid;
select set_config('t.m1', (select id::text from public.members where workspace_id = current_setting('t.ws')::uuid limit 1), true);
insert into public.members (workspace_id, user_id, status)
select current_setting('t.ws')::uuid, ('00000000-0000-4000-8000-00004690f00' || n)::uuid, 'active' from generate_series(2, 4) n;
select set_config('t.m' || n, (select id::text from public.members where workspace_id = current_setting('t.ws')::uuid
                                 and user_id = ('00000000-0000-4000-8000-00004690f00' || n)::uuid), true)
  from generate_series(2, 4) n;

-- L > O > D > S1, S2; and L > O2 > D2 > S3
insert into public.levels (id, workspace_id, name) values ('00000000-0000-4000-8000-0000004690a1', current_setting('t.ws')::uuid, 'L');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  ('00000000-0000-4000-8000-0000004690a2', current_setting('t.ws')::uuid, '00000000-0000-4000-8000-0000004690a1', 'O', 0, 0, 10, 10),
  ('00000000-0000-4000-8000-0000004690a6', current_setting('t.ws')::uuid, '00000000-0000-4000-8000-0000004690a1', 'O2', 20, 0, 10, 10);
insert into public.desks (id, workspace_id, office_id, x, y, w, h) values
  ('00000000-0000-4000-8000-0000004690a3', current_setting('t.ws')::uuid, '00000000-0000-4000-8000-0000004690a2', 1, 1, 4, 2),
  ('00000000-0000-4000-8000-0000004690a7', current_setting('t.ws')::uuid, '00000000-0000-4000-8000-0000004690a6', 21, 1, 4, 2);
insert into public.seats (id, workspace_id, desk_id, x, y) values
  ('00000000-0000-4000-8000-0000004690a4', current_setting('t.ws')::uuid, '00000000-0000-4000-8000-0000004690a3', 1, 1),
  ('00000000-0000-4000-8000-0000004690a5', current_setting('t.ws')::uuid, '00000000-0000-4000-8000-0000004690a3', 2, 1),
  ('00000000-0000-4000-8000-0000004690a8', current_setting('t.ws')::uuid, '00000000-0000-4000-8000-0000004690a7', 21, 1);

insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  ('00000000-0000-4000-8000-0000004690b1', current_setting('t.ws')::uuid, 'Yoga', 1500, 60, 'class', 12, 'on_site');
insert into public.session_practitioners (id, workspace_id, display_name) values
  ('00000000-0000-4000-8000-0000004690b2', current_setting('t.ws')::uuid, 'Ana'),
  ('00000000-0000-4000-8000-0000004690b3', current_setting('t.ws')::uuid, 'Bea');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (current_setting('t.ws')::uuid, '00000000-0000-4000-8000-0000004690b2', '00000000-0000-4000-8000-0000004690b1'),
  (current_setting('t.ws')::uuid, '00000000-0000-4000-8000-0000004690b3', '00000000-0000-4000-8000-0000004690b1');
-- R on the office, R2 without a place, R3 on the table
insert into public.session_rooms (id, workspace_id, name, capacity, place_kind, place_id) values
  ('00000000-0000-4000-8000-0000004690c1', current_setting('t.ws')::uuid, 'Salle O', 12, 'office', '00000000-0000-4000-8000-0000004690a2'),
  ('00000000-0000-4000-8000-0000004690c2', current_setting('t.ws')::uuid, 'Annexe', 12, null, null),
  ('00000000-0000-4000-8000-0000004690c3', current_setting('t.ws')::uuid, 'Table room', 1, 'desk', '00000000-0000-4000-8000-0000004690a3');

-- a booking tomorrow (UTC hours, minutes past the hour); a class tomorrow in a room, by a practitioner, with its buffers
create function pg_temp.book(p_kind text, p_id text, p_from numeric, p_to numeric, p_member text) returns void language plpgsql as $$
begin
  execute format('insert into public.reservations (workspace_id, member_id, %I, starts_at, ends_at) values ($1, $2, $3, $4, $5)', p_kind)
    using current_setting('t.ws')::uuid, current_setting(p_member)::uuid, p_id::uuid,
          date_trunc('day', now()) + interval '1 day' + make_interval(mins => (p_from * 60)::int),
          date_trunc('day', now()) + interval '1 day' + make_interval(mins => (p_to * 60)::int);
end;
$$;
create function pg_temp.cls(p_room text, p_from numeric, p_to numeric, p_before int default 0, p_after int default 0,
                            p_practitioner text default '00000000-0000-4000-8000-0000004690b2') returns void language plpgsql as $$
begin
  insert into public.sessions (workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at,
                               buffer_before_minutes, buffer_after_minutes, capacity, origin, state)
  values (current_setting('t.ws')::uuid, '00000000-0000-4000-8000-0000004690b1', p_practitioner::uuid, p_room::uuid,
          date_trunc('day', now()) + interval '1 day' + make_interval(mins => (p_from * 60)::int),
          date_trunc('day', now()) + interval '1 day' + make_interval(mins => (p_to * 60)::int),
          p_before, p_after, 8, 'single', 'scheduled');
end;
$$;

-- ── a class on the office against a booking below it ──
select lives_ok($$select pg_temp.book('seat_id', '00000000-0000-4000-8000-0000004690a4', 9, 10, 't.m1')$$, 'a seat in the office is booked 9-10');
select throws_ok($$select pg_temp.cls('00000000-0000-4000-8000-0000004690c1', 9.5, 10.5)$$, 'DKO15', null,
                 'a class in the room on that office is refused while the seat below is booked');
select lives_ok($$select pg_temp.cls('00000000-0000-4000-8000-0000004690c1', 10.5, 11.5)$$, 'the class once the seat is free');

-- ── bookings against the class: the office, its level, a seat below; not another office ──
select throws_ok($$select pg_temp.book('office_id', '00000000-0000-4000-8000-0000004690a2', 11, 12, 't.m2')$$, 'DKK37', null,
                 'the office itself is refused while it holds the class');
select throws_ok($$select pg_temp.book('level_id', '00000000-0000-4000-8000-0000004690a1', 11, 12, 't.m2')$$, 'DKK37', null,
                 'and the level above it');
select throws_ok($$select pg_temp.book('seat_id', '00000000-0000-4000-8000-0000004690a5', 11, 11.25, 't.m2')$$, 'DKK37', null,
                 'and a seat below it');
select lives_ok($$select pg_temp.book('seat_id', '00000000-0000-4000-8000-0000004690a8', 11, 12, 't.m3')$$,
                'a seat of another office of the same level is not');

-- ── buffers count on both sides ──
select lives_ok($$select pg_temp.cls('00000000-0000-4000-8000-0000004690c1', 13, 14, 0, 30)$$, 'a class 13-14 with 30 minutes after');
select throws_ok($$select pg_temp.book('desk_id', '00000000-0000-4000-8000-0000004690a3', 14.25, 15, 't.m2')$$, 'DKK37', null,
                 'a desk below it in the class''s after-buffer is refused');
select lives_ok($$select pg_temp.book('desk_id', '00000000-0000-4000-8000-0000004690a3', 14.5, 15, 't.m2')$$, 'and free once the buffer ends');
select lives_ok($$select pg_temp.book('seat_id', '00000000-0000-4000-8000-0000004690a4', 15.5, 15.8, 't.m3')$$, 'a seat booked 15:30-15:48');
select throws_ok($$select pg_temp.cls('00000000-0000-4000-8000-0000004690c1', 16, 17, 30)$$, 'DKO15', null,
                 'a class at 16 with 30 minutes before meets it');

-- ── a cancelled booking frees the slot ──
update public.reservations set status = 'cancelled'
 where workspace_id = current_setting('t.ws')::uuid and seat_id = '00000000-0000-4000-8000-0000004690a4'
   and starts_at = date_trunc('day', now()) + interval '1 day' + interval '15 hours 30 minutes';
select lives_ok($$select pg_temp.cls('00000000-0000-4000-8000-0000004690c1', 16, 17, 30)$$, 'the booking cancelled, the class takes the slot');

-- ── a room on the table, a room on the office: bookings at the place and above it ──
select lives_ok($$select pg_temp.book('desk_id', '00000000-0000-4000-8000-0000004690a3', 18, 19, 't.m2')$$, 'the desk is booked 18-19');
select throws_ok($$select pg_temp.cls('00000000-0000-4000-8000-0000004690c3', 18.5, 19.5)$$, 'DKO15', null,
                 'a class in the room on that table is refused');
select lives_ok($$select pg_temp.book('office_id', '00000000-0000-4000-8000-0000004690a2', 20, 21, 't.m3')$$, 'the office is booked 20-21');
select throws_ok($$select pg_temp.cls('00000000-0000-4000-8000-0000004690c1', 20.5, 21.5)$$, 'DKO15', null,
                 'a class in the room on that very office is refused');
select lives_ok($$select pg_temp.book('level_id', '00000000-0000-4000-8000-0000004690a1', 22, 23, 't.m4')$$, 'the level is booked 22-23');
select throws_ok($$select pg_temp.cls('00000000-0000-4000-8000-0000004690c1', 22.25, 22.75)$$, 'DKO15', null,
                 'a class in a room on an office of that level is refused');

-- ── a room without a place is not guarded; placing a room is not refused for its bookings (1117) ──
select lives_ok($$select pg_temp.cls('00000000-0000-4000-8000-0000004690c2', 9.5, 10.25, 0, 0, '00000000-0000-4000-8000-0000004690b3')$$,
                'a class in a room without a place meets no booking');
select lives_ok($$update public.session_rooms set place_kind = 'office', place_id = '00000000-0000-4000-8000-0000004690a2'
                   where id = '00000000-0000-4000-8000-0000004690c2'$$,
                'that room is placed on the office although its class meets the booked seat (listed since 1117, 719)');
update public.session_rooms set place_kind = null, place_id = null where id = '00000000-0000-4000-8000-0000004690c2';
select throws_ok($$update public.session_rooms set place_kind = 'desk', place_id = '00000000-0000-4000-8000-0000004690b1'
                    where id = '00000000-0000-4000-8000-0000004690c2'$$, 'DKO01', null,
                 'a room is a place of its own business only');

-- ── the timetable skips an occurrence that meets a booking, and says so ──
select pg_temp.book('office_id', '00000000-0000-4000-8000-0000004690a2', 23.5, 25.5, 't.m1');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-00004690f001","role":"authenticated","aal":"aal2"}', true);
set local role authenticated;
select set_config('t.gen', public.session_entry_save(current_setting('t.ws')::uuid, null, null, jsonb_build_object(
  'service_id', '00000000-0000-4000-8000-0000004690b1', 'practitioner_id', '00000000-0000-4000-8000-0000004690b3',
  'room_id', '00000000-0000-4000-8000-0000004690c1',
  'weekday', extract(isodow from (date_trunc('day', now()) + interval '2 days') at time zone 'Europe/Paris')::int,
  'starts_local', to_char((date_trunc('day', now()) + interval '2 days' + interval '0 hours') at time zone 'Europe/Paris', 'HH24:MI'),
  'valid_from', ((date_trunc('day', now()) + interval '2 days') at time zone 'Europe/Paris')::date,
  'valid_until', ((date_trunc('day', now()) + interval '2 days') at time zone 'Europe/Paris')::date))::text, true);
reset role;
select is(jsonb_array_length(current_setting('t.gen')::jsonb -> 'sessions' -> 'skipped'), 1,
          'the occurrence that meets the booked office is skipped and reported, not made');

-- ── the upgrade of 1105 over rooms in the shape before it ──
insert into public.session_rooms (id, workspace_id, name, capacity, seat_id) values
  ('00000000-0000-4000-8000-0000004690d1', current_setting('t.ws')::uuid, 'Linked', 1, '00000000-0000-4000-8000-0000004690a5'),
  ('00000000-0000-4000-8000-0000004690d3', current_setting('t.ws')::uuid, 'Unlinked', 4, null);
-- a link to a seat of another business, as an older writer could leave it (the link's check off for this one row)
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by) values
  ('00000000-0000-4000-8000-0000004690e1', 'Elsewhere', 'FR', 'EUR', 'Europe/Paris', '00000000-0000-4000-8000-00004690f001');
insert into public.levels (id, workspace_id, name) values
  ('00000000-0000-4000-8000-0000004690e2', '00000000-0000-4000-8000-0000004690e1', 'E');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  ('00000000-0000-4000-8000-0000004690e3', '00000000-0000-4000-8000-0000004690e1', '00000000-0000-4000-8000-0000004690e2', 'EO', 0, 0, 10, 10);
insert into public.desks (id, workspace_id, office_id, x, y, w, h) values
  ('00000000-0000-4000-8000-0000004690e4', '00000000-0000-4000-8000-0000004690e1', '00000000-0000-4000-8000-0000004690e3', 1, 1, 4, 2);
insert into public.seats (id, workspace_id, desk_id, x, y) values
  ('00000000-0000-4000-8000-0000004690ff', '00000000-0000-4000-8000-0000004690e1', '00000000-0000-4000-8000-0000004690e4', 1, 1);
alter table public.session_rooms disable trigger session_rooms_seat;
insert into public.session_rooms (id, workspace_id, name, capacity, seat_id) values
  ('00000000-0000-4000-8000-0000004690d2', current_setting('t.ws')::uuid, 'Stray link', 1, '00000000-0000-4000-8000-0000004690ff');
alter table public.session_rooms enable trigger session_rooms_seat;

-- 1105's step under 1105's shape, without the rule that refuses a seat since 1112 (714 replays 1112 after it)
alter table public.session_rooms drop constraint session_rooms_place_shape;
alter table public.session_rooms add constraint session_rooms_place_shape
  check ((place_kind is null) = (place_id is null) and (place_kind is null or place_kind in ('seat', 'desk', 'office', 'level')));
alter table public.session_rooms disable trigger session_rooms_place;
-- BEGIN UPGRADE 1105_session_room_is_a_place.sql
update public.session_rooms r
   set place_kind = 'seat', place_id = r.seat_id
 where r.seat_id is not null and r.place_id is null
   and exists (select 1 from public.seats s where s.id = r.seat_id and s.workspace_id = r.workspace_id);
-- END UPGRADE

select is((select (place_kind, place_id)::text from public.session_rooms where id = '00000000-0000-4000-8000-0000004690d1'),
          '(seat,00000000-0000-4000-8000-0000004690a5)', 'a room linked to a seat of its business is that seat');
select is((select place_id from public.session_rooms where id = '00000000-0000-4000-8000-0000004690d2'), null::uuid,
          'a link to a seat of another business gives no place');
select is((select place_id from public.session_rooms where id = '00000000-0000-4000-8000-0000004690d3'), null::uuid,
          'a room without a link stays without a place');
select is((select string_agg(coalesce(seat_id::text, '-'), ',' order by name) from public.session_rooms
            where id in ('00000000-0000-4000-8000-0000004690d1', '00000000-0000-4000-8000-0000004690d2',
                         '00000000-0000-4000-8000-0000004690d3')),
          '00000000-0000-4000-8000-0000004690a5,00000000-0000-4000-8000-0000004690ff,-',
          'every seat link is kept as typed');


select * from finish();
rollback;
