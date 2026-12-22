-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Booking paths, named refusals (1271). create_reservation, kiosk_act, kiosk_identify, admin_create_reservation_for and
-- assert_seat_not_blocked refuse with a code and the sentence they had. A walk-up whose slot start is refused by a
-- booking rule (the seat or the level taken early, the member's own booking then, a slot longer than allowed) books once
-- from now; refused again, it is refused. A trigger of this test that raises a code no booking rule has ends the call and
-- writes nothing. A place that holds a class, or an unknown one, booked through mcp_execute_v1, answers conflict with its
-- reason and writes its idempotency row. The workspace's time zone is chosen so that its local time is between 12:00 and
-- 13:00 whenever the test runs: now is always inside the working day (8:00 to 18:00). Rolled back.
begin;
-- assistants act only for Google accounts: every test user of this file gets a Google identity
create function public.zz_954_google_identity() returns trigger language plpgsql as $g$
begin
  insert into auth.identities (id, provider_id, user_id, identity_data, provider, created_at, updated_at)
  values (gen_random_uuid(), 'google-' || new.id, new.id,
          jsonb_build_object('sub', 'google-' || new.id), 'google', now(), now());
  return new;
end $g$;
create trigger zz_954_google_identity after insert on auth.users
  for each row execute function public.zz_954_google_identity();
select plan(32);

create function pg_temp.u(p text) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-0000009540' || p)::uuid $$;
create function pg_temp.ws() returns uuid language sql as $$ select current_setting('t.ws')::uuid $$;
create function pg_temp.act_as(p_user uuid, p_client text default null) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', jsonb_strip_nulls(jsonb_build_object('sub', p_user, 'role', 'authenticated',
    'amr', jsonb_build_array(jsonb_build_object('method', 'oauth')), 'aal', 'aal2', 'client_id', p_client))::text, true);
  execute 'set local role authenticated';
end $$;
-- an hour of the workspace's day, p_days days from today
create function pg_temp.at(p_hour int, p_days int default 0) returns timestamptz language sql as $$
  select ((now() at time zone current_setting('t.tz'))::date + p_days + make_interval(hours => p_hour))
         at time zone current_setting('t.tz') $$;
-- what p_sql answers the user: 'ok', or the refusal's code and sentence; nothing it did stays
create function pg_temp.answer(p_user text, p_sql text) returns text language plpgsql as $$
begin
  perform pg_temp.act_as(pg_temp.u(p_user));
  execute p_sql;
  raise exception 'ok' using errcode = 'ZZ000';
exception when others then
  return case when sqlstate = 'ZZ000' then sqlerrm else sqlstate || ' ' || sqlerrm end;
end $$;
-- the walk-up p_sql of member b2 after p_setup: how many bookings it is present on, and their window; nothing stays
create function pg_temp.walk(p_user text, p_setup text, p_sql text) returns text language plpgsql as $$
declare v text;
begin
  if p_setup is not null then execute p_setup; end if;
  perform pg_temp.act_as(pg_temp.u(p_user));
  execute p_sql;
  reset role;
  select count(*) || ' from ' || case when min(starts_at) = now() then 'now' else min(starts_at)::text end
         || ' to ' || case when max(ends_at) = pg_temp.at(18) then 'the end of the day' else max(ends_at)::text end
    into v from public.reservations where member_id = pg_temp.u('b2') and status = 'checked_in';
  raise exception '%', v using errcode = 'ZZ000';
exception when others then
  return case when sqlstate = 'ZZ000' then sqlerrm else sqlstate end;
end $$;
-- p_sql as the user, its error left to the caller
create function pg_temp.run_as(p_user text, p_sql text) returns void language plpgsql as $$
begin
  perform pg_temp.act_as(pg_temp.u(p_user));
  execute p_sql;
  reset role;
end $$;
-- the calls: a booking of a seat, a kiosk act on a seat or a level, a booking for a member
create function pg_temp.book(p_seat uuid, p_from timestamptz, p_to timestamptz, p_walk_up boolean default false)
returns text language sql as $$
  select format('select public.create_reservation(%L, %L, null, %L, %L, %L)', pg_temp.ws(), p_seat, p_from, p_to, p_walk_up) $$;
create function pg_temp.kiosk(p_badge text, p_action text, p_seat uuid, p_level uuid, p_from timestamptz, p_to timestamptz)
returns text language sql as $$
  select format('select public.kiosk_act(%L, %L, %L, %L, %L, %L, %L)', pg_temp.ws(), p_badge, p_action, p_seat, p_from, p_to, p_level) $$;
create function pg_temp.identify(p_badge text) returns text language sql as $$
  select format('select public.kiosk_identify(%L, %L)', pg_temp.ws(), p_badge) $$;
create function pg_temp.book_for(p_member uuid, p_seat uuid) returns text language sql as $$
  select format('select public.admin_create_reservation_for(%L, %L, %L, %L, %L)', pg_temp.ws(), p_member, p_seat,
                pg_temp.at(8, 1), pg_temp.at(18, 1)) $$;
-- a booking held by p_member on p_seat today, from p_from to p_to
create function pg_temp.held(p_member text, p_seat text, p_from int, p_to int) returns text language sql as $$
  select format('insert into public.reservations (workspace_id, member_id, seat_id, starts_at, ends_at, status) '
                'values (%L, %L, %L, %L, %L, ''reserved'')',
                pg_temp.ws(), pg_temp.u(p_member), pg_temp.u(p_seat), pg_temp.at(p_from), pg_temp.at(p_to)) $$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- Etc/GMT-n is n hours EAST of Greenwich: the zone where it is now between 12:00 and 13:00
select set_config('t.tz', 'Etc/GMT' || case when h < 12 then '-' || (12 - h) when h > 12 then '+' || (h - 12) else '' end, true)
  from (select extract(hour from now() at time zone 'UTC')::int as h) x;

-- a1 the owner, a2 a member who books and has the assistant, a3 an admin without the right to book, a4 another member,
-- a5 the kiosk, a6 a former member whose badge was not taken back
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(s), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       s || '@booking-refusals.test', '', now(), now(), now()
  from unnest(array['a1', 'a2', 'a3', 'a4', 'a5', 'a6']) s;
select set_config('t.i', public.installation_id()::text, true);
delete from public.identity_authority;
insert into public.identity_authority (kind, issuer) values ('native', 'https://auth.deskilo.test/auth/v1');
insert into public.mcp_clients (client_id, name) values ('claude-test', 'Test assistant') on conflict do nothing;
update public.mcp_runtime set enabled = true;
select pg_temp.act_as(pg_temp.u('a1'));
select public.finalize_identity_binding();
select set_config('t.ws', public.create_workspace('Booking refusals', 'FR', 'EUR', current_setting('t.tz'), 'dev', false,
                                                  null)::text, true);
select pg_temp.act_as(pg_temp.u('a2'));
select public.finalize_identity_binding();
reset role;
update public.workspaces
   set feature_flags = coalesce(feature_flags, '{}'::jsonb)
         || '{"levelBooking": true, "kioskMode": true, "mcpAccess": true, "services": true, "sessions": true}',
       role_permissions = '{"member": ["makeReservations"], "admin": ["manageReservations"]}',
       booking_rules = booking_rules || '{"open_weekdays":[1,2,3,4,5,6,7],"granularity":"full_day","work_start_minutes":480,
         "half_boundary_minutes":720,"work_end_minutes":1080,"simultaneous_reservations":1}'
 where id = pg_temp.ws();
insert into public.members (id, workspace_id, user_id, status, is_admin, is_kiosk, can_reserve_level) values
  (pg_temp.u('b2'), pg_temp.ws(), pg_temp.u('a2'), 'active', false, false, true),
  (pg_temp.u('b3'), pg_temp.ws(), pg_temp.u('a3'), 'active', true, false, false),
  (pg_temp.u('b4'), pg_temp.ws(), pg_temp.u('a4'), 'active', false, false, false),
  (pg_temp.u('b5'), pg_temp.ws(), pg_temp.u('a5'), 'active', false, true, false),
  (pg_temp.u('b6'), pg_temp.ws(), pg_temp.u('a6'), 'exited', false, false, false);
insert into public.member_badges (workspace_id, member_id, token_hash)
select pg_temp.ws(), pg_temp.u(m), public.badge_token_hash('954-' || m) from unnest(array['b2', 'b3', 'b6']) m;
-- level L1 > office O1 > desk D1 > seats S1 and S2; level L2 with seat S3, apart from them
insert into public.levels (id, workspace_id, name, bookable_as_whole) values
  (pg_temp.u('11'), pg_temp.ws(), 'L1', true), (pg_temp.u('21'), pg_temp.ws(), 'L2', true);
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  (pg_temp.u('12'), pg_temp.ws(), pg_temp.u('11'), 'O1', 0, 0, 10, 10),
  (pg_temp.u('22'), pg_temp.ws(), pg_temp.u('21'), 'O2', 0, 0, 10, 10);
insert into public.desks (id, workspace_id, office_id, x, y, w, h) values
  (pg_temp.u('13'), pg_temp.ws(), pg_temp.u('12'), 1, 1, 4, 2), (pg_temp.u('23'), pg_temp.ws(), pg_temp.u('22'), 1, 1, 4, 2);
insert into public.seats (id, workspace_id, desk_id, x, y) values
  (pg_temp.u('14'), pg_temp.ws(), pg_temp.u('13'), 1, 1), (pg_temp.u('15'), pg_temp.ws(), pg_temp.u('13'), 2, 1),
  (pg_temp.u('24'), pg_temp.ws(), pg_temp.u('23'), 1, 1);

-- ── each refusal: its code, and the sentence it had ──────────────────────────
select is(pg_temp.answer('a3', pg_temp.book(pg_temp.u('14'), pg_temp.at(8, 1), pg_temp.at(18, 1))),
  'DKN01 not allowed to make reservations', 'create_reservation: no right to book');
select is(pg_temp.answer('a5', pg_temp.kiosk('954-b3', 'reserve', pg_temp.u('14'), null, pg_temp.at(8, 1), pg_temp.at(18, 1))),
  'DKN01 not allowed to make reservations', 'kiosk_act: the badge''s member has no right to book');
select is(pg_temp.answer('a2', pg_temp.book(pg_temp.u('99'), pg_temp.at(8, 1), pg_temp.at(18, 1))),
  'DKK41 unknown seat', 'create_reservation: an unknown seat');
select is(pg_temp.answer('a5', pg_temp.kiosk('954-b2', 'reserve', pg_temp.u('99'), null, pg_temp.at(8, 1), pg_temp.at(18, 1))),
  'DKK41 unknown seat', 'kiosk_act: an unknown seat');
select is(pg_temp.answer('a1', pg_temp.book_for(pg_temp.u('b2'), pg_temp.u('99'))),
  'DKK41 unknown seat', 'admin_create_reservation_for: an unknown seat');
select throws_ok(format('select public.assert_seat_not_blocked(%L, %L, %L)', pg_temp.u('99'), pg_temp.at(8, 1), pg_temp.at(18, 1)),
  'DKK41', 'unknown seat', 'assert_seat_not_blocked: an unknown seat');
select is(pg_temp.answer('a2', pg_temp.book(null, pg_temp.at(8, 1), pg_temp.at(18, 1))),
  'DKK41 exactly one of seat, desk, office or level required', 'create_reservation: no place');
select is(pg_temp.answer('a1', pg_temp.book_for(pg_temp.u('b2'), null)),
  'DKK41 exactly one of seat or level required', 'admin_create_reservation_for: no place');
select is(pg_temp.answer('a5', pg_temp.kiosk('954-b2', 'dance', pg_temp.u('14'), null, pg_temp.at(8, 1), pg_temp.at(18, 1))),
  'DKK41 unknown kiosk action', 'kiosk_act: an unknown action');
select is(pg_temp.answer('a5', pg_temp.kiosk('954-b2', 'reserve', pg_temp.u('14'), null, null, null)),
  'DKK41 seat or level, and window required', 'kiosk_act: no window');
select is(pg_temp.answer('a1', pg_temp.book_for(pg_temp.u('b6'), pg_temp.u('14'))),
  'DKN04 unknown subject member', 'admin_create_reservation_for: for a former member');
select is(pg_temp.answer('a2', pg_temp.kiosk('954-b2', 'reserve', pg_temp.u('14'), null, pg_temp.at(8, 1), pg_temp.at(18, 1))),
  'DKN01 not a kiosk of this workspace', 'kiosk_act: called by a member, not a kiosk');
select is(pg_temp.answer('a2', pg_temp.identify('954-b2')),
  'DKN01 not a kiosk of this workspace', 'kiosk_identify: called by a member, not a kiosk');
select is(pg_temp.answer('a5', pg_temp.kiosk('954-b6', 'reserve', pg_temp.u('14'), null, pg_temp.at(8, 1), pg_temp.at(18, 1))),
  'DKK27 badge member not active', 'kiosk_act: a former member''s badge');
select is(pg_temp.answer('a5', pg_temp.identify('954-b6')),
  'DKK27 badge member not active', 'kiosk_identify: a former member''s badge');
select is(pg_temp.answer('a5', pg_temp.kiosk('954-nobody', 'reserve', pg_temp.u('14'), null, pg_temp.at(8, 1), pg_temp.at(18, 1))),
  'DKK47 badge not recognized', 'kiosk_act: an unknown badge');
select is(pg_temp.answer('a5', pg_temp.identify('954-nobody')),
  'DKK47 badge not recognized', 'kiosk_identify: an unknown badge');

-- ── a walk-up refused from the slot's start books once, from now ─────────────
select is(pg_temp.walk('a2', pg_temp.held('b4', '14', 8, 9), pg_temp.book(pg_temp.u('14'), now(), pg_temp.at(18), true)),
  '1 from now to the end of the day', 'create_reservation: the seat was taken early (the exclusion constraint)');
select is(pg_temp.walk('a2', pg_temp.held('b2', '24', 8, 9), pg_temp.book(pg_temp.u('14'), now(), pg_temp.at(18), true)),
  '1 from now to the end of the day', 'create_reservation: the member''s own earlier booking elsewhere (DKK19)');
select is(pg_temp.walk('a2', format('update public.workspaces set booking_rules = booking_rules || ''{"max_duration_minutes": 420}'' where id = %L',
                                    pg_temp.ws()), pg_temp.book(pg_temp.u('14'), now(), pg_temp.at(18), true)),
  '1 from now to the end of the day', 'create_reservation: the whole slot is longer than a booking may be (DKK10)');
select is(pg_temp.walk('a5', pg_temp.held('b4', '14', 8, 9),
                       pg_temp.kiosk('954-b2', 'check_in', pg_temp.u('14'), null, now(), pg_temp.at(18))),
  '1 from now to the end of the day', 'kiosk_act, a seat taken early');
select is(pg_temp.walk('a5', pg_temp.held('b4', '14', 8, 9),
                       pg_temp.kiosk('954-b2', 'check_in', null, pg_temp.u('11'), now(), pg_temp.at(18))),
  '1 from now to the end of the day', 'kiosk_act, a level one of whose seats was taken early (DKK26)');
select is(pg_temp.walk('a2', pg_temp.held('b4', '14', 8, 9) || '; ' || pg_temp.held('b4', '14', 16, 17),
                       pg_temp.book(pg_temp.u('14'), now(), pg_temp.at(18), true)),
  '23P01', 'a seat taken early and later too: the second try is refused, and there is no third');

-- ── a fault is not a booking refusal: it ends the call ───────────────────────
-- a trigger of this test raises, for b2's booking from the slot's start only, a code no booking rule raises
create function public.zz_954_unexpected() returns trigger language plpgsql as $$
begin
  if new.member_id = current_setting('t.fail_member', true)::uuid
     and new.starts_at = current_setting('t.fail_at', true)::timestamptz then
    raise exception 'an error no booking rule raises' using errcode = 'ZZ954';
  end if;
  return new;
end $$;
select set_config('t.fail_member', pg_temp.u('b2')::text, true), set_config('t.fail_at', pg_temp.at(8)::text, true);
create trigger zz_954_unexpected before insert on public.reservations
  for each row execute function public.zz_954_unexpected();
select throws_ok(format('select pg_temp.run_as(''a2'', %L)', pg_temp.book(pg_temp.u('14'), now(), pg_temp.at(18), true)),
  'ZZ954', 'an error no booking rule raises', 'create_reservation: an unexpected error is raised, not tried again');
select throws_ok(format('select pg_temp.run_as(''a5'', %L)',
                        pg_temp.kiosk('954-b2', 'check_in', pg_temp.u('14'), null, now(), pg_temp.at(18))),
  'ZZ954', 'an error no booking rule raises', 'kiosk_act, a seat: the same');
select throws_ok(format('select pg_temp.run_as(''a5'', %L)',
                        pg_temp.kiosk('954-b2', 'check_in', null, pg_temp.u('11'), now(), pg_temp.at(18))),
  'ZZ954', 'an error no booking rule raises', 'kiosk_act, a level: the same');
select is((select count(*)::int from public.reservations where workspace_id = pg_temp.ws()), 0, 'and nothing is written');
drop trigger zz_954_unexpected on public.reservations;

-- ── an assistant's refused booking is an answer, kept for its request id ─────
-- a class holds office O1 tomorrow from 10:00 to 11:00
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u('31'), pg_temp.ws(), 'Yoga', 1500, 60, 'class', 12, 'on_site');
insert into public.session_practitioners (id, workspace_id, display_name) values (pg_temp.u('32'), pg_temp.ws(), 'Ana');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.ws(), pg_temp.u('32'), pg_temp.u('31'));
insert into public.session_rooms (id, workspace_id, name, capacity, place_kind, place_id) values
  (pg_temp.u('33'), pg_temp.ws(), 'Salle O', 12, 'office', pg_temp.u('12'));
insert into public.sessions (workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at,
                             buffer_before_minutes, buffer_after_minutes, capacity, origin, state) values
  (pg_temp.ws(), pg_temp.u('31'), pg_temp.u('32'), pg_temp.u('33'), pg_temp.at(10, 1), pg_temp.at(11, 1), 0, 0, 8, 'single',
   'scheduled');
select public.operator_grant_database_admin(pg_temp.u('a1'));
select pg_temp.act_as(pg_temp.u('a1'));
select public.decide_mcp_eligibility(pg_temp.u('a2'), pg_temp.u('e1'), true);
select public.save_mcp_policy(pg_temp.ws(), 0, gen_random_uuid(), true, array['create_reservation'], 'own');
reset role;
insert into public.mcp_connections (installation_id, local_user_id, binding_id, client_id)
select public.installation_id(), local_user_id, id, 'claude-test' from public.identity_bindings
 where local_user_id = pg_temp.u('a2') and status = 'active';
insert into public.mcp_connection_scopes (connection_id, workspace_id, operations)
select c.id, pg_temp.ws(), array['create_reservation'] from public.mcp_connections c where c.local_user_id = pg_temp.u('a2');
-- a2's assistant books p_seat tomorrow under the request id p_request
create function pg_temp.assistant_books(p_seat uuid, p_request uuid) returns jsonb language plpgsql as $$
declare v jsonb;
begin
  perform pg_temp.act_as(pg_temp.u('a2'), 'claude-test');
  v := public.mcp_execute_v1(current_setting('t.i')::uuid, pg_temp.ws(), 'create_reservation', jsonb_build_object(
    'seat_id', p_seat, 'starts_at', to_jsonb(pg_temp.at(8, 1)) #>> '{}', 'ends_at', to_jsonb(pg_temp.at(18, 1)) #>> '{}'), p_request);
  reset role;
  return v;
end $$;
grant execute on all functions in schema pg_temp to authenticated, anon;
select set_config('t.class', pg_temp.assistant_books(pg_temp.u('14'), pg_temp.u('f1'))::text, true);
select is((current_setting('t.class')::jsonb ->> 'status') || ': ' || (current_setting('t.class')::jsonb -> 'data' ->> 'reason'),
  'conflict: the place holds a class then', 'a place that holds a class: conflict, the reason in the data');
select is((select status || ', ' || (outcome ->> 'status') from public.mcp_idempotency where request_id = pg_temp.u('f1')),
  'refused, conflict', 'the refusal is kept for its request id');
select is(pg_temp.assistant_books(pg_temp.u('14'), pg_temp.u('f1')), current_setting('t.class')::jsonb,
  'the same request answers the same');
select set_config('t.unknown', pg_temp.assistant_books(pg_temp.u('99'), pg_temp.u('f2'))::text, true);
select is((current_setting('t.unknown')::jsonb ->> 'status') || ': ' || (current_setting('t.unknown')::jsonb -> 'data' ->> 'reason'),
  'conflict: unknown seat', 'an unknown seat: conflict, the reason in the data');

-- ── the second try names its refusals: no catch-all is left ──────────────────
select ok((select count(*) = 2 and bool_and(prosrc !~* 'when\s+others' and prosrc ~ 'exclusion_violation')
             from pg_proc
            where oid in ('public.create_reservation(uuid, uuid, uuid, timestamp with time zone, timestamp with time zone, boolean, uuid, uuid)'::regprocedure,
                          'public.kiosk_act(uuid, text, text, uuid, timestamp with time zone, timestamp with time zone, uuid)'::regprocedure)),
  'create_reservation and kiosk_act name the refusals a walk-up is tried again after');

select * from finish();
rollback;
