-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3630 (1065, studio S1): the session model. Whoever manages the services records rooms and practitioners of their business
-- while the sessions are on; a plain member, a business with the sessions off and an assistant cannot. A service kept in stock is
-- never offered as a session; an offered one has a duration. A session's service, practitioner and room are its business's own;
-- a practitioner or a room is never occupied twice, buffers included, on the half-open rule; a draft or a cancelled session
-- occupies nothing; an online service needs no room, one on site does; an appointment holds one person; a course is one series
-- with its enrolment. Rolled back.
begin;
select plan(31);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00003630' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.run_as(n int, p_sql text, p_delegated boolean default false) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims',
    (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')
     || case when p_delegated then '{"client_id": "assistant"}'::jsonb else '{}'::jsonb end)::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  -- what follows a call runs as the server again (no user): a server write is tested as one
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
-- a session as the server (no direct writer yet: S2 brings the command); its error, or 'ok'
create function pg_temp.session(p_id int, p_ws int, p_service int, p_practitioner int, p_room int, p_from text, p_to text,
                                p_state text default 'scheduled', p_capacity int default 8, p_after int default 0) returns text
language plpgsql as $f$
declare d text;
begin
  insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, buffer_after_minutes,
                               capacity, origin, state)
  values (pg_temp.u(p_id), pg_temp.u(p_ws), pg_temp.u(p_service), pg_temp.u(p_practitioner),
          case when p_room > 0 then pg_temp.u(p_room) end, p_from::timestamptz, p_to::timestamptz, p_after, p_capacity,
          'single', p_state);
  return 'ok';
exception when others then
  get stacked diagnostics d = pg_exception_detail;
  return 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
end $f$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'studio3630-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Studio A', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"services": true, "sessions": true}'),
  (pg_temp.u(102), 'Studio B', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(3), '{"services": true, "sessions": true}'),
  (pg_temp.u(103), 'Studio off', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"services": true, "sessions": false}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(102), pg_temp.u(3), true, true, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(103), pg_temp.u(1), true, true, 'active', '2026-01-01');
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 1500, 60, 'class', 12, 'on_site'),
  (pg_temp.u(302), pg_temp.u(101), 'Massage', 6000, 60, 'appointment', 1, 'on_site'),
  (pg_temp.u(303), pg_temp.u(101), 'Online pilates', 1200, 45, 'class', 30, 'online'),
  (pg_temp.u(304), pg_temp.u(102), 'Yoga B', 1500, 60, 'class', 12, 'on_site');

-- ── the service ──
select is(pg_temp.run_as(1, format($s$update public.services set stockable = true where id = %L returning 'x'$s$, pg_temp.u(301))),
          'ERR 23514', 'a service offered as a session is never kept in stock');
select is(pg_temp.run_as(1, format($s$update public.services set duration_minutes = null where id = %L returning 'x'$s$, pg_temp.u(301))),
          'ERR 23514', 'an offered service has a duration');

-- ── rooms and practitioners: who writes ──
select is(pg_temp.run_as(1, format($s$insert into public.session_rooms (id, workspace_id, name, kind, capacity)
          values (%L, %L, 'Studio 1', 'yoga', 12) returning 'ok'$s$, pg_temp.u(401), pg_temp.u(101))), 'ok',
          'whoever manages the services records a room');
select is(pg_temp.run_as(1, format($s$insert into public.session_practitioners (id, workspace_id, display_name)
          values (%L, %L, 'Ana') returning 'ok'$s$, pg_temp.u(501), pg_temp.u(101))), 'ok',
          'and a practitioner, with no account, membership or employment');
select is(pg_temp.run_as(1, format($s$insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
          values (%L, %L, %L), (%L, %L, %L), (%L, %L, %L) returning 'ok'$s$,
          pg_temp.u(101), pg_temp.u(501), pg_temp.u(301), pg_temp.u(101), pg_temp.u(501), pg_temp.u(302),
          pg_temp.u(101), pg_temp.u(501), pg_temp.u(303))), 'ok', 'with the services she gives');
select is(pg_temp.run_as(1, format($s$insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, starts, ends)
          values (%L, %L, 1, '09:00', '13:00') returning 'ok'$s$, pg_temp.u(101), pg_temp.u(501))), 'ok',
          'and her weekly hours');
select is(pg_temp.run_as(1, format($s$insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, on_date, starts, ends)
          values (%L, %L, 1, '2026-12-24', '09:00', '13:00') returning 'ok'$s$, pg_temp.u(101), pg_temp.u(501))), 'ERR 23514',
          'an hour is either weekly or on a date, not both');
select is(pg_temp.run_as(2, format($s$insert into public.session_rooms (workspace_id, name) values (%L, 'Back room') returning 'ok'$s$,
          pg_temp.u(101))), 'ERR 42501', 'a plain member records no room');
select is(pg_temp.run_as(1, format($s$insert into public.session_rooms (workspace_id, name) values (%L, 'Back room') returning 'ok'$s$,
          pg_temp.u(103))), 'ERR DKN01', 'nor anyone while the sessions are off');
select is(pg_temp.run_as(1, format($s$insert into public.session_rooms (workspace_id, name) values (%L, 'Back room') returning 'ok'$s$,
          pg_temp.u(101)), true) like 'ERR %', true, 'nor an assistant');
select is(pg_temp.run_as(3, format($s$select count(*)::text from public.session_rooms where workspace_id = %L$s$, pg_temp.u(101))), '0',
          'another business reads none of them');
select is(pg_temp.run_as(1, format($s$insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
          values (%L, %L, %L) returning 'ok'$s$, pg_temp.u(101), pg_temp.u(501), pg_temp.u(304))), 'ERR DKO01 service_not_offered',
          'a practitioner gives no service of another business');

-- ── sessions: whose, and where ──
select is(pg_temp.session(601, 101, 304, 501, 401, '2026-12-07 09:00+01', '2026-12-07 10:00+01'), 'ERR DKO01 service_not_offered',
          'a session never takes another business''s service');
select is(pg_temp.session(601, 101, 301, 501, 401, '2026-12-07 09:00+01', '2026-12-07 10:00+01'), 'ok', 'a class in its room');
select is(pg_temp.session(602, 101, 301, 501, 401, '2026-12-07 09:30+01', '2026-12-07 10:30+01'), 'ERR DKO02 practitioner_taken',
          'the practitioner is never in two sessions at once');
select is(pg_temp.session(603, 101, 301, 501, 401, '2026-12-07 10:00+01', '2026-12-07 11:00+01'), 'ok',
          'a session may start when the last one ends (half-open)');
select is(pg_temp.session(604, 101, 301, 501, 401, '2026-12-07 11:00+01', '2026-12-07 12:00+01', 'scheduled', 8, 15), 'ok',
          'its buffer after counts from its end');
select is(pg_temp.session(605, 101, 301, 501, 401, '2026-12-07 12:10+01', '2026-12-07 13:00+01'), 'ERR DKO02 practitioner_taken',
          'so a session inside that buffer is refused');
select is(pg_temp.session(606, 101, 301, 501, 401, '2026-12-07 09:00+01', '2026-12-07 10:00+01', 'draft'), 'ok',
          'a draft occupies nothing');
select is(pg_temp.session(607, 101, 303, 501, 0, '2026-12-08 09:00+01', '2026-12-08 10:00+01'), 'ok',
          'an online class needs no room');
select is(pg_temp.session(608, 101, 302, 501, 0, '2026-12-08 11:00+01', '2026-12-08 12:00+01', 'scheduled', 1), 'ERR DKO01 room_required',
          'an appointment on site does');
select is(pg_temp.session(609, 101, 302, 501, 401, '2026-12-09 09:00+01', '2026-12-09 10:00+01', 'scheduled', 2),
          'ERR DKO01 appointment_capacity', 'an appointment holds one person');

-- ── a course ──
insert into public.session_course_series (id, workspace_id, service_id, title, occurrences)
values (pg_temp.u(701), pg_temp.u(101), pg_temp.u(301), 'Yoga for beginners', 3);
insert into public.session_enrolments (workspace_id, course_series_id, member_id) values (pg_temp.u(101), pg_temp.u(701), pg_temp.u(202));
select is((select count(*)::int from public.session_enrolments where course_series_id = pg_temp.u(701)), 1,
          'a course is one series of three occurrences with its enrolment');

-- ── privacy and the business ──
insert into public.session_bookings (workspace_id, session_id, member_id) values (pg_temp.u(101), pg_temp.u(601), pg_temp.u(202));
select is(pg_temp.run_as(2, format($s$select count(*)::text from public.session_bookings where workspace_id = %L$s$, pg_temp.u(101))), '1',
          'a person reads their own booking');
select is(pg_temp.run_as(2, format($s$select count(*)::text from public.session_practitioners where workspace_id = %L$s$, pg_temp.u(101))), '0',
          'but a plain member reads no practitioner record');
select is(pg_temp.run_as(1, format($s$update public.session_rooms set workspace_id = %L where id = %L returning 'x'$s$, pg_temp.u(103), pg_temp.u(401))),
          'ERR DKO01 business_fixed', 'a room never moves to another business');
select is(pg_temp.run_as(1, format($s$insert into public.session_practitioners (workspace_id, display_name, member_id)
          values (%L, 'Bo', %L) returning 'ok'$s$, pg_temp.u(101), pg_temp.u(202))), 'ERR DKO01 member_link_elsewhere',
          'whoever manages the services links no member to a practitioner (the link command does)');
-- the link as its command writes it (server side): it starts without consent, even when written with it
insert into public.session_practitioners (id, workspace_id, display_name, member_id, public_consent)
values (pg_temp.u(502), pg_temp.u(101), 'Bo', pg_temp.u(202), true);
select is((select public_consent from public.session_practitioners where id = pg_temp.u(502)), false,
          'a new link starts without consent, whoever writes it');
select is(pg_temp.run_as(1, format($s$update public.session_practitioners set public_consent = true where id = %L returning 'ok'$s$, pg_temp.u(502))),
          'ERR DKO01 consent_self_only', 'only a linked practitioner gives their consent to the public page');
select is(pg_temp.run_as(2, format($s$update public.session_practitioners set public_consent = true where id = %L returning 'ok'$s$, pg_temp.u(502))),
          'null', 'and the practitioner, who manages no services, cannot write the row at all (their own consent is S14a''s command)');

-- ── the feature ──
select ok(exists (select 1 from public.feature_registry_entries where feature_key = 'sessions' and parent = 'services'),
          'the sessions are a feature under the services, proposed to the studio kinds');

select * from finish();
rollback;
