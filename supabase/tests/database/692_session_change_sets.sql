-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3636 (1092, studio S7 PR 2): the planner's change set. A draft is saved whole over the revision read and never reaches
-- the timetable or the sessions. Its publication applies its changes in order, all or none: a change refused (a
-- practitioner taken, an entry changed since it was planned) refuses the whole publication with the change's own code and
-- its position, and leaves the timetable, the sessions and the draft as they were. A publication names the booked
-- sessions it kept as they were (1131). The same request again answers the same
-- publication and changes nothing; a published draft is never published or saved again. Two changes to one entry chain.
-- Who may: whoever manages the services, with the sessions on; nobody writes a draft directly, and a member without the
-- right reads none. Rolled back.
begin;
select plan(33);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00003636' || lpad(n::text, 4, '0'))::uuid;
$$;
-- a statement as person n; its error with detail and hint, or its value
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text; h text;
begin
  perform set_config('request.jwt.claims',
    jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail, h = pg_exception_hint;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '') || coalesce(' @' || nullif(h, ''), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
-- the day the plan starts on: a week from today, its weekday the entries'
create function pg_temp.d() returns date language sql stable as $$ select public.workspace_today(pg_temp.u(101)) + 7 $$;
create function pg_temp.dow() returns int language sql stable as $$ select extract(isodow from pg_temp.d())::int $$;
-- an entry's whole shape, as the timetable's save takes it
create function pg_temp.entry(p_practitioner int, p_room int, p_at text) returns jsonb language sql stable as $$
  select jsonb_build_object('service_id', pg_temp.u(301), 'practitioner_id', pg_temp.u(p_practitioner),
    'room_id', pg_temp.u(p_room), 'weekday', pg_temp.dow(), 'starts_local', p_at, 'duration_minutes', 60, 'capacity', 12,
    'valid_from', pg_temp.d(), 'valid_until', pg_temp.d() + 21);
$$;
-- the hours of an entry's sessions, Paris time
create function pg_temp.hours(p_entry int) returns text language sql stable as $$
  select coalesce(string_agg(distinct to_char(s.starts_at at time zone 'Europe/Paris', 'HH24:MI'), ' '), '-')
    from public.sessions s where s.entry_id = pg_temp.u(p_entry) and s.state = 'scheduled';
$$;
create function pg_temp.entries() returns int language sql stable as $$
  select count(*)::int from public.session_timetable_entries where workspace_id = pg_temp.u(101);
$$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'studio3636-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Studio planner', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"services": true, "sessions": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01');
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 1500, 60, 'class', 12, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Studio 1', 'yoga', 12),
  (pg_temp.u(402), pg_temp.u(101), 'Studio 2', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana'),
  (pg_temp.u(502), pg_temp.u(101), 'Ben');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
select pg_temp.u(101), p, pg_temp.u(301) from unnest(array[pg_temp.u(501), pg_temp.u(502)]) p;
-- the timetable as published: Ana in Studio 1 at 10:00, for four weeks from next week
insert into public.session_timetable_entries (id, workspace_id, service_id, practitioner_id, room_id, weekday, starts_local,
  duration_minutes, capacity, valid_from, valid_until)
select pg_temp.u(701), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.u(401), pg_temp.dow(), '10:00', 60, 12,
       pg_temp.d(), pg_temp.d() + 21;
select public.session_generate(pg_temp.u(701), public.session_horizon(pg_temp.u(101)));
create temp table before as select count(*)::int n from public.sessions where workspace_id = pg_temp.u(101);
grant select on before to authenticated;

-- ── who may ──
select is(pg_temp.run_as(2, $s$select public.session_change_set_save(pg_temp.u(101), null, null, 'x', '[]')::text$s$),
          'ERR DKN01 not_allowed', 'a member without the right to manage the services saves no draft');
select alike(pg_temp.run_as(1, $s$insert into public.session_change_sets (workspace_id) values (pg_temp.u(101))
                                  returning id::text$s$), 'ERR 42501%', 'nobody writes a draft directly');

-- ── a draft of three changes, the third clashing ──
-- 1: Ana's class moves to 11:00; 2: Ben gives a class in Studio 2 at 10:00; 3: Ana in Studio 2 at 11:00, the hour she
-- now teaches in Studio 1
create temp table draft as
select (pg_temp.run_as(1, format($s$select public.session_change_set_save(pg_temp.u(101), null, null, 'Next week',
  %L::jsonb)::text$s$, jsonb_build_array(
    jsonb_build_object('kind', 'entry', 'entry_id', pg_temp.u(701), 'expected_revision', 1,
                       'entry', pg_temp.entry(501, 401, '11:00')),
    jsonb_build_object('kind', 'entry', 'entry', pg_temp.entry(502, 402, '10:00')),
    jsonb_build_object('kind', 'entry', 'entry', pg_temp.entry(501, 402, '11:00'))))))::jsonb r;
grant select on draft to authenticated;
select is((select (r ->> 'revision')::int from draft), 1, 'a new draft is saved at revision 1');
create function pg_temp.set_id() returns uuid language sql stable as $$ select (r ->> 'set_id')::uuid from draft $$;
grant execute on function pg_temp.set_id() to authenticated;
select is((select count(*)::int from public.sessions where workspace_id = pg_temp.u(101)), (select n from before),
          'a draft makes no session');
select is(pg_temp.hours(701), '10:00', 'and leaves the timetable as it was');

select alike(pg_temp.run_as(1, $s$select public.session_change_set_publish(pg_temp.u(101), pg_temp.set_id(), 1,
                                  pg_temp.u(901))::text$s$),
            'ERR DKO02 practitioner_taken @item:3 %', 'the clashing change refuses the publication, with its code and position');
select is(pg_temp.hours(701), '10:00', 'nothing of the first change stays');
select is(pg_temp.entries(), 1, 'nor of the second');
select is((select count(*)::int from public.sessions where workspace_id = pg_temp.u(101)), (select n from before),
          'the sessions are as they were');
select is((select state || ' ' || revision from public.session_change_sets where id = pg_temp.set_id()), 'draft 1',
          'the draft stays as saved');

-- ── the draft saved again, over the revision read ──
select is(pg_temp.run_as(1, format($s$select public.session_change_set_save(pg_temp.u(101), pg_temp.set_id(), 1, null,
  %L::jsonb) ->> 'revision'$s$, jsonb_build_array(
    jsonb_build_object('kind', 'entry', 'entry_id', pg_temp.u(701), 'expected_revision', 1,
                       'entry', pg_temp.entry(501, 401, '11:00')),
    jsonb_build_object('kind', 'entry', 'entry', pg_temp.entry(502, 402, '10:00'))))),
  '2', 'the draft without its clash is saved whole at revision 2');
select is(pg_temp.run_as(1, $s$select public.session_change_set_save(pg_temp.u(101), pg_temp.set_id(), 1, null, '[]')::text$s$),
          'ERR DKO05 2', 'a save over an old revision is refused');
select is(pg_temp.run_as(1, $s$select public.session_change_set_save(pg_temp.u(101), pg_temp.set_id(), 2, null,
                                 '[{"kind": "entry"}]')::text$s$),
          'ERR DKO01 item_malformed @item:1', 'a change the publication could not read is refused at its position');
select is(pg_temp.run_as(1, $s$select public.session_change_set_publish(pg_temp.u(101), pg_temp.set_id(), 1,
                                 pg_temp.u(901))::text$s$),
          'ERR DKO05 2', 'a publication of an old revision is refused');
select is(pg_temp.run_as(1, $s$select public.session_change_set_publish(pg_temp.u(101), pg_temp.set_id(), 2, null)::text$s$),
          'ERR DKG11 {"field": "request_id", "reason": "missing"}', 'a publication needs a request id');

-- ── the publication ──
create temp table published as
select pg_temp.run_as(1, $s$select public.session_change_set_publish(pg_temp.u(101), pg_temp.set_id(), 2,
                                pg_temp.u(902))::text$s$)::jsonb r;
grant select on published to authenticated;
select is((select jsonb_array_length(r -> 'applied') from published), 2, 'both changes are applied');
select is((select r -> 'kept' from published), '[]'::jsonb, 'nobody booked: the publication kept nothing');
select is(pg_temp.hours(701), '11:00', 'Ana''s class is at 11:00');
select is(pg_temp.entries(), 2, 'Ben''s class is on the timetable');
select is((select revision from public.session_timetable_entries where id = pg_temp.u(701)), 2, 'Ana''s entry is at revision 2');
select is((select state || ' ' || revision from public.session_change_sets where id = pg_temp.set_id()), 'published 3',
          'the draft is published');

select is(pg_temp.run_as(1, $s$select public.session_change_set_publish(pg_temp.u(101), pg_temp.set_id(), 2,
                                 pg_temp.u(902))::text$s$)::jsonb,
          (select r from published) || '{"replayed": true}', 'the same request answers the same publication');
select is(pg_temp.entries(), 2, 'and changes nothing');
select is(pg_temp.run_as(1, $s$select public.session_change_set_publish(pg_temp.u(101), pg_temp.set_id(), 3,
                                 pg_temp.u(903))::text$s$),
          'ERR DKO01 set_published', 'a published draft is not published again');
select is(pg_temp.run_as(1, $s$select public.session_change_set_save(pg_temp.u(101), pg_temp.set_id(), 3, null, '[]')::text$s$),
          'ERR DKO01 set_published', 'nor saved again');

-- ── two changes to one entry chain; a change planned on an old revision is refused ──
select is(pg_temp.run_as(1, format($s$select public.session_change_set_publish(pg_temp.u(101),
    (public.session_change_set_save(pg_temp.u(101), null, null, 'chain', %L::jsonb) ->> 'set_id')::uuid, 1,
    pg_temp.u(904)) -> 'applied' -> 1 ->> 'revision'$s$, jsonb_build_array(
      jsonb_build_object('kind', 'exception', 'entry_id', pg_temp.u(701), 'expected_revision', 2,
                         'recurrence_date', pg_temp.d() + 7, 'change', jsonb_build_object('kind', 'cancelled')),
      jsonb_build_object('kind', 'entry', 'entry_id', pg_temp.u(701), 'expected_revision', 2,
                         'entry', pg_temp.entry(501, 401, '12:00'))))),
  '4', 'the second change to an entry is applied on the revision the first leaves');
select is(pg_temp.hours(701), '12:00', 'Ana''s class is at 12:00');
select is(pg_temp.run_as(1, format($s$select public.session_change_set_publish(pg_temp.u(101),
    (public.session_change_set_save(pg_temp.u(101), null, null, 'stale', %L::jsonb) ->> 'set_id')::uuid, 1,
    pg_temp.u(905))::text$s$, jsonb_build_array(
      jsonb_build_object('kind', 'entry', 'entry_id', pg_temp.u(701), 'expected_revision', 2,
                         'entry', pg_temp.entry(501, 401, '09:00'))))),
  'ERR DKO05 4 @item:1', 'a change planned on an entry since changed is refused, not written over it');
select is(pg_temp.hours(701), '12:00', 'and the timetable keeps the later change');

-- ── who reads ──
select is(pg_temp.run_as(2, $s$select count(*)::text from public.session_change_sets$s$), '0',
          'a member without the right reads no draft');
-- the stale draft went with its refused publication: the first draft and the chain stay
select is(pg_temp.run_as(1, $s$select count(*)::text from public.session_change_sets$s$), '2',
          'whoever manages the services reads the business''s drafts');

-- ── a booked class the change keeps (1131) ──
create temp table booked as
select s.id from public.sessions s where s.entry_id = pg_temp.u(701) and s.recurrence_date = pg_temp.d() + 14;
insert into public.session_bookings (workspace_id, session_id, member_id, state)
select pg_temp.u(101), id, pg_temp.u(202), 'booked' from booked;
select is(pg_temp.run_as(1, format($s$select public.session_change_set_publish(pg_temp.u(101),
    (public.session_change_set_save(pg_temp.u(101), null, null, 'later', %L::jsonb) ->> 'set_id')::uuid, 1,
    pg_temp.u(906)) -> 'kept' -> 0 ->> 'session_id'$s$, jsonb_build_array(
      jsonb_build_object('kind', 'entry', 'entry_id', pg_temp.u(701), 'expected_revision', 4,
                         'entry', pg_temp.entry(501, 401, '13:00'))))),
  (select id::text from booked), 'the publication names the booked session it kept');
select is(pg_temp.hours(701), '12:00 13:00', 'the booked date keeps its hour, the others move');

select * from finish();
rollback;
