-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5348 (studio S19, the desk's half): the desk reassigns an appointment to another practitioner at the same time. Only
-- whoever books for any practitioner does: a practitioner holding bookOwnAppointments only is refused, and so is
-- someone of no business. The new practitioner gives the service, works then and is free then; the room is kept, or
-- another free one of the service's kind is taken. A refusal changes nothing: the appointment stays with its
-- practitioner, in its room, its booking untouched. The same request id answers the same reassignment once more.
-- Rolled back.
begin;
select plan(24);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00053480' || lpad(n::text, 4, '0'))::uuid;
$$;
-- the day of the appointments: three days from now, on the business's calendar
create function pg_temp.d() returns date language sql stable as $$
  select (now() at time zone 'Europe/Paris')::date + 3
$$;
create function pg_temp.at(p_hh text) returns timestamptz language sql stable as $$
  select (pg_temp.d() + p_hh::time) at time zone 'Europe/Paris'
$$;
-- as person n: the statement's text, or the refusal's state and reason
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    perform set_config('t.detail', coalesce(d, ''), true);
    v := 'ERR ' || sqlstate || coalesce(' ' || (nullif(d, '')::jsonb ->> 'reason'), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
create function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k else p end
$f$;
-- person n books themselves (member m) with a practitioner at a time; the answer as text, its session id kept under
-- [p_key] (a refusal keeps no id, and the first assertion says why)
create function pg_temp.book(p_key text, n int, p_req int, p_service int, p_practitioner int, p_hh text, p_member int)
returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.run_as(n, format('select public.book_appointment_once(%L, %L, %L, %L, %L, %L)::text', pg_temp.u(101),
    pg_temp.u(p_req), pg_temp.u(p_service), pg_temp.u(p_practitioner), pg_temp.at(p_hh), pg_temp.u(p_member)));
  perform set_config(p_key, coalesce(pg_temp.f(v, 'session_id'), pg_temp.u(999)::text), false);
  if v not like '{%' then
    perform set_config(p_key, pg_temp.u(999)::text, false);
  end if;
  return pg_temp.f(v, 'state');
end $f$;
-- as person n, the appointment [p_session] handed to [p_practitioner], in [p_room] or (null) its own
create function pg_temp.reassign(n int, p_req int, p_session text, p_practitioner int, p_room int default null)
returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.appointment_reassign_v1(%L, %L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), current_setting(p_session), pg_temp.u(p_practitioner),
    case when p_room is null then null else pg_temp.u(p_room) end))
$f$;
-- who gives the appointment [p_session] and where, as "practitioner room"
create function pg_temp.held(p_session text) returns text language sql as $f$
  select format('%s %s', p.display_name, r.name) from public.sessions s
    join public.session_practitioners p on p.id = s.practitioner_id
    left join public.session_rooms r on r.id = s.room_id
   where s.id = current_setting(p_session)::uuid
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 the owner (books for any practitioner); 2 Dalia's own account (holds bookOwnAppointments through the member role,
-- linked to her practitioner); 3 someone of no business; 4 Clara and 5 Bea, clients who book themselves.
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'reassign5348-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Studio Reassign', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "sessions": true, "sessionAppointments": true}',
   '{"member": ["makeReservations", "bookOwnAppointments"]}');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at, managed_name) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01', ''),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01', ''),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '2026-01-01', ''),
  (pg_temp.u(205), pg_temp.u(101), pg_temp.u(5), false, false, 'active', '2026-01-01', '');
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, room_kind,
                             delivery, session_step_minutes) values
  (pg_temp.u(301), pg_temp.u(101), 'Deep-tissue massage', 0, 60, 'appointment', 1, 'treatment', 'on_site', 60),
  (pg_temp.u(302), pg_temp.u(101), 'Private lesson', 0, 60, 'appointment', 1, 'studio', 'on_site', 60);
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Cabin1', 'treatment', 1), (pg_temp.u(402), pg_temp.u(101), 'Cabin2', 'treatment', 1),
  (pg_temp.u(403), pg_temp.u(101), 'Studio', 'studio', 6);
-- Dalia gives the lesson; Emil the massage and the lesson; Fay and Gus the massage
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values
  (pg_temp.u(501), pg_temp.u(101), 'Dalia', pg_temp.u(202)), (pg_temp.u(502), pg_temp.u(101), 'Emil', null),
  (pg_temp.u(503), pg_temp.u(101), 'Fay', null), (pg_temp.u(504), pg_temp.u(101), 'Gus', null);
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(302)), (pg_temp.u(101), pg_temp.u(502), pg_temp.u(301)),
  (pg_temp.u(101), pg_temp.u(502), pg_temp.u(302)), (pg_temp.u(101), pg_temp.u(503), pg_temp.u(301)),
  (pg_temp.u(101), pg_temp.u(504), pg_temp.u(301));
insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, on_date, starts, ends, available)
select pg_temp.u(101), pg_temp.u(p), extract(isodow from pg_temp.d())::int, null, '09:00'::time, '18:00'::time, true
  from unnest(array[501, 502, 503, 504]) p;
-- Dalia is away from 16:00 to 17:00 on that day only
insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, on_date, starts, ends, available)
values (pg_temp.u(101), pg_temp.u(501), null, pg_temp.d(), '16:00'::time, '17:00'::time, false);

-- Clara books Emil's massage at 10:00 (Cabin1) and his lessons at 14:00 and 16:00; Bea, Fay's massage at 10:00 (Cabin2)
select is(concat_ws(',', pg_temp.book('t.massage', 4, 901, 301, 502, '10:00', 204),
                         pg_temp.book('t.fay', 5, 902, 301, 503, '10:00', 205),
                         pg_temp.book('t.lesson', 4, 903, 302, 502, '14:00', 204),
                         pg_temp.book('t.late', 4, 904, 302, 502, '16:00', 204)),
          'booked,booked,booked,booked', 'four appointments booked');
-- ── who may ──
select is(pg_temp.reassign(2, 911, 't.lesson', 501), 'ERR DKO08 own_only',
          'Dalia, holding bookOwnAppointments only, takes no appointment of Emil''s');
select is(pg_temp.reassign(3, 912, 't.lesson', 501), 'ERR DKN01', 'someone of no business reassigns nothing');
select is(pg_temp.held('t.lesson'), 'Emil Studio', 'and the lesson is still Emil''s');

-- ── refused, nothing changes ──
select is(pg_temp.reassign(1, 913, 't.massage', 501), 'ERR DKO08 not_delivered', 'Dalia does not give the massage');
select is(pg_temp.reassign(1, 914, 't.massage', 503), 'ERR DKO08 practitioner_busy',
          'Fay is not free at 10:00: she gives a massage then');
select ok(current_setting('t.detail')::jsonb -> 'next' -> 0 ->> 'starts_at' is not null,
          'the refusal names Fay''s next free time');
select is(pg_temp.held('t.massage') || ' / ' || pg_temp.held('t.fay'), 'Emil Cabin1 / Fay Cabin2',
          'the reassignment is atomic: both massages stay as they were');
select is(pg_temp.reassign(1, 915, 't.massage', 504, 402), 'ERR DKO08 no_room', 'Cabin2 is not free at 10:00');
select is(pg_temp.reassign(1, 916, 't.massage', 504, 403), 'ERR DKO08 no_room', 'the studio takes no massage');
select is(pg_temp.held('t.massage'), 'Emil Cabin1', 'Emil keeps his massage and his room');
select is(pg_temp.reassign(1, 917, 't.late', 501), 'ERR DKO08 practitioner_busy', 'Dalia is away at 16:00');
select is(pg_temp.held('t.late'), 'Emil Studio', 'the late lesson stays Emil''s');
select is(pg_temp.run_as(1, format('select public.appointment_reassign_v1(%L, %L, %L, %L)::text', pg_temp.u(101),
          pg_temp.u(918), pg_temp.u(999), pg_temp.u(501))), 'ERR DKO08 not_movable', 'no such appointment');

-- ── reassigned ──
select is(pg_temp.f(pg_temp.reassign(1, 920, 't.lesson', 501), 'practitioner_id'), pg_temp.u(501)::text,
          'the owner hands Emil''s 14:00 lesson to Dalia');
select is(pg_temp.held('t.lesson'), 'Dalia Studio', 'in the same room');
select is((select count(*)::int from public.session_bookings b
            where b.session_id = current_setting('t.lesson')::uuid and b.member_id = pg_temp.u(204) and b.state = 'booked'),
          1, 'Clara keeps her booking, the same one');
select is(pg_temp.f(pg_temp.reassign(1, 920, 't.lesson', 501), 'replayed'), 'true', 'the same request answers once more');
select is(pg_temp.reassign(1, 920, 't.lesson', 502), 'ERR DKO10', 'the same request id for another practitioner is refused');
select is(pg_temp.f(pg_temp.reassign(1, 921, 't.massage', 504, 402), 'room_id'), 'ERR DKO08 no_room',
          'Cabin2 is still taken');
select is(pg_temp.f(pg_temp.reassign(1, 922, 't.massage', 504), 'room_id'), pg_temp.u(401)::text,
          'Gus takes Emil''s massage, keeping Cabin1');
select is((select count(*)::int from public.sessions s
            where s.workspace_id = pg_temp.u(101) and s.practitioner_id = pg_temp.u(502)
              and s.starts_at = pg_temp.at('10:00') and public.session_state_occupies(s.state)), 0,
          'Emil''s 10:00 is free again: the old slot went with the new one');
-- Emil, free again at 14:00, takes the lesson back
select is(pg_temp.f(pg_temp.reassign(1, 924, 't.lesson', 502), 'practitioner_id'), pg_temp.u(502)::text,
          'Emil, free again at 14:00, takes the lesson back');

update public.workspaces set feature_flags = feature_flags || '{"sessionAppointments": false}' where id = pg_temp.u(101);
select is(pg_temp.reassign(1, 925, 't.lesson', 501), 'ERR DKN01', 'the appointments off, nothing is reassigned');

select * from finish();
rollback;
