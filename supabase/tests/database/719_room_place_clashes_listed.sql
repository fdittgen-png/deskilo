-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4719 (1117): a class room is given an office or a level even while a seat in it is booked during one of the room's
-- classes: the save goes through, and the booking is listed as a clash (who, where, when, the class), for whoever
-- manages the services and nobody else. From then on the rule holds both ways: a new booking in the place during a
-- class is refused (DKK37), and so is a new class over a booking in the place (DKO15). A seat is still refused (DKO01).
-- Rolled back.
begin;
select plan(13);

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select ('00000000-0000-4000-8000-00004719f00' || n)::uuid, '00000000-0000-0000-0000-000000000000', 'authenticated',
       'authenticated', 'room4719-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 2) n;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-00004719f001","role":"authenticated"}', true);
set local role authenticated;
select set_config('t.ws', public.create_workspace('Clashes listed', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null)::text, true);
reset role;
update public.workspaces set feature_flags = coalesce(feature_flags, '{}'::jsonb) || '{"services": true, "sessions": true}'
 where id = current_setting('t.ws')::uuid;
select set_config('t.m1', (select id::text from public.members where workspace_id = current_setting('t.ws')::uuid limit 1), true);
insert into public.members (workspace_id, user_id, status)
values (current_setting('t.ws')::uuid, '00000000-0000-4000-8000-00004719f002', 'active');
select set_config('t.m2', (select id::text from public.members where workspace_id = current_setting('t.ws')::uuid
                             and user_id = '00000000-0000-4000-8000-00004719f002'), true);

-- L > O > D > S1, S2; and L > O2 > D2 > S3
insert into public.levels (id, workspace_id, name) values ('00000000-0000-4000-8000-0000004719a1', current_setting('t.ws')::uuid, 'Étage 1');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  ('00000000-0000-4000-8000-0000004719a2', current_setting('t.ws')::uuid, '00000000-0000-4000-8000-0000004719a1', 'Bureau A', 0, 0, 10, 10),
  ('00000000-0000-4000-8000-0000004719a6', current_setting('t.ws')::uuid, '00000000-0000-4000-8000-0000004719a1', 'Bureau B', 20, 0, 10, 10);
insert into public.desks (id, workspace_id, office_id, x, y, w, h) values
  ('00000000-0000-4000-8000-0000004719a3', current_setting('t.ws')::uuid, '00000000-0000-4000-8000-0000004719a2', 1, 1, 4, 2),
  ('00000000-0000-4000-8000-0000004719a7', current_setting('t.ws')::uuid, '00000000-0000-4000-8000-0000004719a6', 21, 1, 4, 2);
insert into public.seats (id, workspace_id, desk_id, x, y, name) values
  ('00000000-0000-4000-8000-0000004719a4', current_setting('t.ws')::uuid, '00000000-0000-4000-8000-0000004719a3', 1, 1, 'A1'),
  ('00000000-0000-4000-8000-0000004719a5', current_setting('t.ws')::uuid, '00000000-0000-4000-8000-0000004719a3', 2, 1, 'A2'),
  ('00000000-0000-4000-8000-0000004719a8', current_setting('t.ws')::uuid, '00000000-0000-4000-8000-0000004719a7', 21, 1, 'B1');
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  ('00000000-0000-4000-8000-0000004719b1', current_setting('t.ws')::uuid, 'Yoga', 1500, 60, 'class', 12, 'on_site');
insert into public.session_practitioners (id, workspace_id, display_name) values
  ('00000000-0000-4000-8000-0000004719b2', current_setting('t.ws')::uuid, 'Ana');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (current_setting('t.ws')::uuid, '00000000-0000-4000-8000-0000004719b2', '00000000-0000-4000-8000-0000004719b1');
-- two rooms without a place yet
insert into public.session_rooms (id, workspace_id, name, capacity) values
  ('00000000-0000-4000-8000-0000004719c1', current_setting('t.ws')::uuid, 'Salle A', 12),
  ('00000000-0000-4000-8000-0000004719c2', current_setting('t.ws')::uuid, 'Grande salle', 40);

-- a booking tomorrow (UTC hours); a class tomorrow in a room
create function pg_temp.book(p_kind text, p_id text, p_from numeric, p_to numeric) returns void language plpgsql as $$
begin
  execute format('insert into public.reservations (workspace_id, member_id, %I, starts_at, ends_at) values ($1, $2, $3, $4, $5)', p_kind)
    using current_setting('t.ws')::uuid, current_setting('t.m2')::uuid, p_id::uuid,
          date_trunc('day', now()) + interval '1 day' + make_interval(mins => (p_from * 60)::int),
          date_trunc('day', now()) + interval '1 day' + make_interval(mins => (p_to * 60)::int);
end;
$$;
create function pg_temp.cls(p_room text, p_from numeric, p_to numeric) returns void language plpgsql as $$
begin
  insert into public.sessions (workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at,
                               buffer_before_minutes, buffer_after_minutes, capacity, origin, state)
  values (current_setting('t.ws')::uuid, '00000000-0000-4000-8000-0000004719b1', '00000000-0000-4000-8000-0000004719b2',
          p_room::uuid, date_trunc('day', now()) + interval '1 day' + make_interval(mins => (p_from * 60)::int),
          date_trunc('day', now()) + interval '1 day' + make_interval(mins => (p_to * 60)::int), 0, 0, 8, 'single', 'scheduled');
end;
$$;
-- the room's clashes, read as the member [sub]
create function pg_temp.clashes(p_sub text, p_room text) returns jsonb language plpgsql as $$
declare v jsonb;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p_sub, 'role', 'authenticated')::text, true);
  set local role authenticated;
  v := public.session_room_place_clashes_v1(current_setting('t.ws')::uuid, p_room::uuid);
  reset role;
  return v;
end;
$$;

-- seat A1 of office A booked 9-10, and Salle A (no place yet) holds a class 9:30-10:30;
-- seat B1 of office B booked 13-14, and the Grande salle holds a class 13:30-14:30
select pg_temp.book('seat_id', '00000000-0000-4000-8000-0000004719a4', 9, 10);
select pg_temp.cls('00000000-0000-4000-8000-0000004719c1', 9.5, 10.5);
select pg_temp.book('seat_id', '00000000-0000-4000-8000-0000004719a8', 13, 14);
select pg_temp.cls('00000000-0000-4000-8000-0000004719c2', 13.5, 14.5);

-- ── an office with a booked seat during the room's class: saved, and the booking listed ──
select lives_ok($$update public.session_rooms set place_kind = 'office', place_id = '00000000-0000-4000-8000-0000004719a2'
                   where id = '00000000-0000-4000-8000-0000004719c1'$$,
                'a room is given an office although a seat in it is booked during its class');
select is((select place_id from public.session_rooms where id = '00000000-0000-4000-8000-0000004719c1'),
          '00000000-0000-4000-8000-0000004719a2'::uuid, 'the office is saved');
select is(jsonb_array_length(pg_temp.clashes('00000000-0000-4000-8000-00004719f001', '00000000-0000-4000-8000-0000004719c1')), 1,
          'one clash is listed');
select is((select (c->>'place_kind') || ' ' || (c->>'place') || ' · ' || (c->>'class') || ' · ' ||
                  ((c->>'reservation_id') = (select id::text from public.reservations
                                               where seat_id = '00000000-0000-4000-8000-0000004719a4'))::text
             from jsonb_array_elements(pg_temp.clashes('00000000-0000-4000-8000-00004719f001',
                                                       '00000000-0000-4000-8000-0000004719c1')) c),
          'seat A1 · Yoga · true', 'it names the booking, its place and the class it meets');

-- ── a level the same way: saved, and only the booking that meets this room's class ──
select lives_ok($$update public.session_rooms set place_kind = 'level', place_id = '00000000-0000-4000-8000-0000004719a1'
                   where id = '00000000-0000-4000-8000-0000004719c2'$$,
                'a room is given a level although a seat on it is booked during its class');
select is((select place_kind from public.session_rooms where id = '00000000-0000-4000-8000-0000004719c2'), 'level',
          'the level is saved');
select is((select string_agg(c->>'place', ',')
             from jsonb_array_elements(pg_temp.clashes('00000000-0000-4000-8000-00004719f001',
                                                       '00000000-0000-4000-8000-0000004719c2')) c),
          'B1', 'the seat booked during its class is listed, not the one booked at another time');

-- ── who reads them ──
select throws_ok($$select pg_temp.clashes('00000000-0000-4000-8000-00004719f002', '00000000-0000-4000-8000-0000004719c1')$$,
                 'DKN01', null, 'a member who does not manage the services does not read them');

-- ── from now on, both ways ──
select throws_ok($$select pg_temp.book('seat_id', '00000000-0000-4000-8000-0000004719a5', 10, 10.25)$$, 'DKK37', null,
                 'a new booking in the office during the class is refused');
select pg_temp.book('seat_id', '00000000-0000-4000-8000-0000004719a5', 16, 17);
select throws_ok($$select pg_temp.cls('00000000-0000-4000-8000-0000004719c1', 16.5, 17.5)$$, 'DKO15', null,
                 'a new class over a booking in the office is refused');
select lives_ok($$select pg_temp.cls('00000000-0000-4000-8000-0000004719c1', 18, 19)$$, 'a class once the place is free');

-- ── what still never saves ──
select throws_ok($$update public.session_rooms set place_kind = 'seat', place_id = '00000000-0000-4000-8000-0000004719a4'
                    where id = '00000000-0000-4000-8000-0000004719c1'$$,
                 'DKO01', 'a class room is an office, a table or a level, never a seat', 'a seat is still refused');
select is(jsonb_array_length(pg_temp.clashes('00000000-0000-4000-8000-00004719f001', '00000000-0000-4000-8000-0000004719c1')), 1,
          'the room keeps its office and its one clash');

select * from finish();
rollback;
