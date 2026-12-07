-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4690 step 1b (1109): each side sees the other use as occupied, and no more. A member reads the classes that occupy
-- a room placed on the floor plan (its place, its span with the buffers, the class's name); someone outside the
-- business is refused, and so is a window longer than 62 days. Whoever manages the services reads when each placed
-- room's place is booked, as times only (the answer has no member and no booking in it); a plain member is refused it,
-- and a cancelled booking is not a booked span. Rolled back.
begin;
select plan(9);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00004691' || lpad(n::text, 4, '0'))::uuid;
$$;
-- a statement as user n: its value, or its error with the detail
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  return coalesce(v, 'null');
end $f$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'spans4690-' || n || '@deskilo.test',
       '', now(), now(), now() from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Spans', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"services": true, "sessions": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01');
insert into public.levels (id, workspace_id, name) values (pg_temp.u(301), pg_temp.u(101), 'L');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  (pg_temp.u(302), pg_temp.u(101), pg_temp.u(301), 'Salle Lumière', 0, 0, 10, 10);
insert into public.desks (id, workspace_id, office_id, x, y, w, h) values (pg_temp.u(303), pg_temp.u(101), pg_temp.u(302), 1, 1, 4, 2);
insert into public.seats (id, workspace_id, desk_id, x, y) values (pg_temp.u(304), pg_temp.u(101), pg_temp.u(303), 1, 1);
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(401), pg_temp.u(101), 'Yoga', 1500, 60, 'class', 12, 'on_site');
insert into public.session_practitioners (id, workspace_id, display_name) values (pg_temp.u(402), pg_temp.u(101), 'Ana');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
values (pg_temp.u(101), pg_temp.u(402), pg_temp.u(401));
insert into public.session_rooms (id, workspace_id, name, capacity, place_kind, place_id) values
  (pg_temp.u(501), pg_temp.u(101), 'Studio Lumière', 12, 'office', pg_temp.u(302));
-- a class 09:00-10:00 with 15 minutes after it; a seat of the office booked 11:00-12:00 by the plain member, and a
-- booking of it at 13:00 cancelled
insert into public.sessions (workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, buffer_after_minutes,
                             capacity, origin, state)
values (pg_temp.u(101), pg_temp.u(401), pg_temp.u(402), pg_temp.u(501), '2030-03-05 09:00Z', '2030-03-05 10:00Z', 15, 8,
        'single', 'scheduled');
insert into public.reservations (workspace_id, member_id, seat_id, starts_at, ends_at) values
  (pg_temp.u(101), pg_temp.u(202), pg_temp.u(304), '2030-03-05 11:00Z', '2030-03-05 12:00Z');
insert into public.reservations (workspace_id, member_id, seat_id, starts_at, ends_at, status) values
  (pg_temp.u(101), pg_temp.u(202), pg_temp.u(304), '2030-03-05 13:00Z', '2030-03-05 14:00Z', 'cancelled');

-- ── the classes, for a member ──
select is(pg_temp.run_as(2, format($s$select string_agg(place_kind || ' ' || place_id || ' ' || to_char(starts_at at time zone 'UTC',
          'HH24:MI') || '-' || to_char(ends_at at time zone 'UTC', 'HH24:MI') || ' ' || title, ', ')
          from public.place_class_spans(%L, '2030-03-05 00:00Z', '2030-03-06 00:00Z')$s$, pg_temp.u(101))),
          'office ' || pg_temp.u(302) || ' 09:00-10:15 Yoga', 'a member reads the class on the office, its buffer counted, by its name');
select is(pg_temp.run_as(3, format($s$select count(*)::text from public.place_class_spans(%L, '2030-03-05 00:00Z', '2030-03-06 00:00Z')$s$,
          pg_temp.u(101))), 'ERR DKN01 not_allowed', 'someone outside the business is refused');
select is(pg_temp.run_as(2, format($s$select count(*)::text from public.place_class_spans(%L, '2030-03-01 00:00Z', '2030-06-01 00:00Z')$s$,
          pg_temp.u(101))), 'ERR DKN01 window', 'and so is a window longer than 62 days');
select is(pg_get_function_result('public.place_class_spans(uuid,timestamptz,timestamptz)'::regprocedure),
          'TABLE(place_kind text, place_id uuid, starts_at timestamp with time zone, ends_at timestamp with time zone, title text)',
          'the answer names places, times and class names only');

-- ── the booked room, for whoever manages the services ──
select is(pg_temp.run_as(1, format($s$select string_agg(room_id || ' ' || to_char(starts_at at time zone 'UTC', 'HH24:MI') || '-'
          || to_char(ends_at at time zone 'UTC', 'HH24:MI'), ', ')
          from public.room_booked_spans(%L, '2030-03-05 00:00Z', '2030-03-06 00:00Z')$s$, pg_temp.u(101))),
          pg_temp.u(501) || ' 11:00-12:00', 'the manager reads the room as booked while a seat of its office is, and not the cancelled booking');
select is(pg_temp.run_as(2, format($s$select count(*)::text from public.room_booked_spans(%L, '2030-03-05 00:00Z', '2030-03-06 00:00Z')$s$,
          pg_temp.u(101))), 'ERR DKN01 not_allowed', 'a plain member is refused it');
select is(pg_get_function_result('public.room_booked_spans(uuid,timestamptz,timestamptz)'::regprocedure),
          'TABLE(room_id uuid, starts_at timestamp with time zone, ends_at timestamp with time zone)',
          'the answer names rooms and times only: no member, no booking');
select ok(not has_function_privilege('anon', 'public.place_class_spans(uuid,timestamptz,timestamptz)', 'execute')
          and not has_function_privilege('anon', 'public.room_booked_spans(uuid,timestamptz,timestamptz)', 'execute'),
          'neither is open to an anonymous caller');
select ok(has_function_privilege('authenticated', 'public.place_class_spans(uuid,timestamptz,timestamptz)', 'execute')
          and has_function_privilege('authenticated', 'public.room_booked_spans(uuid,timestamptz,timestamptz)', 'execute'),
          'both answer a signed-in caller, who is then checked');

select * from finish();
rollback;
