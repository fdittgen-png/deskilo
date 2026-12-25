-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A category of services that is an activity: what it says itself (its kind, its words, its booking rules, its rooms, its
-- teachers) goes before what the business says, and what it leaves out stays the business's. The rules of a service, then
-- of its activity, then of the business; a room and a teacher outside the activity refused when a session is made or
-- given another room, teacher or service, never when it is only finished, called off or moved in time; free times and a
-- reassignment inside the activity; the command that saves it. Rolled back.
begin;
select plan(71);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00047330' || lpad(n::text, 4, '0'))::uuid;
$$;
-- the day of the sessions: five days from now, on the business's calendar
create function pg_temp.d() returns date language sql stable as $$
  select (now() at time zone 'Europe/Paris')::date + 5
$$;
create function pg_temp.at(p_hh text) returns timestamptz language sql stable as $$
  select (pg_temp.d() + p_hh::time) at time zone 'Europe/Paris'
$$;
-- as person n, with more claims where given: the statement's text, or the refusal's state and reason
create function pg_temp.run_as(n int, p_sql text, p_claims jsonb default '{}') returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2') || p_claims)::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || case when d like '{%' then d::jsonb ->> 'reason' else nullif(d, '') end, '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
-- as the server itself: ok, or the refusal's state and reason
create function pg_temp.server(p_sql text) returns text language plpgsql as $f$
declare d text;
begin
  execute p_sql;
  return 'ok';
exception when others then
  get stacked diagnostics d = pg_exception_detail;
  return sqlstate || coalesce(' ' || case when d like '{%' then d::jsonb ->> 'reason' else nullif(d, '') end, '');
end $f$;
-- a session of service, practitioner and room (null: none) from a wall time on for an hour
create function pg_temp.session(p_id int, p_service int, p_practitioner int, p_room int, p_hh text) returns text language sql as $f$
  select pg_temp.server(format(
    'insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state)
     values (%L, %L, %L, %L, %L, %L, %L, 1, ''single'', ''scheduled'')',
    pg_temp.u(p_id), pg_temp.u(101), pg_temp.u(p_service), pg_temp.u(p_practitioner), pg_temp.u(p_room), pg_temp.at(p_hh),
    pg_temp.at(p_hh) + interval '1 hour'))
$f$;
create function pg_temp.change(p_id int, p_set text) returns text language sql as $f$
  select pg_temp.server(format('update public.sessions set %s where id = %L', p_set, pg_temp.u(p_id)))
$f$;
-- as person n: saves a category in the business; the answer, or the refusal
create function pg_temp.save(n int, p_req int, p_category jsonb, p_claims jsonb default '{}') returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.service_category_save_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req), p_category), p_claims)
$f$;
-- the free times of a service on the day (null: anyone), each with its practitioner
create function pg_temp.times(p_service int, p_practitioner int) returns text language sql as $f$
  select coalesce(string_agg(p.display_name || ' ' || to_char(f.starts_at at time zone 'Europe/Paris', 'HH24:MI'), ',' order by f.rank, f.starts_at), '')
    from public.session_free_times_core(pg_temp.u(101), pg_temp.u(p_service), pg_temp.u(p_practitioner), pg_temp.d()) f
    join public.session_practitioners p on p.id = f.practitioner_id
$f$;
create function pg_temp.rule(p_service int, p_key text) returns text language sql as $f$
  select public.session_booking_rules(pg_temp.u(101), pg_temp.u(p_service)) ->> p_key
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 the owner; 2 a customer; 3 the owner of another business
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'activity4733-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Studio Activities', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "serviceCategories": true, "sessions": true, "sessionAppointments": true}', '{"member": ["makeReservations"]}'),
  (pg_temp.u(102), 'Next door', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(3),
   '{"services": true, "serviceCategories": true, "sessions": true}', '{}');
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(102), pg_temp.u(3), true, true, 'active', '2026-01-01');
insert into public.service_categories (id, workspace_id, code, label, sort_order) values
  (pg_temp.u(601), pg_temp.u(101), 'yoga', 'Yoga', 10), (pg_temp.u(602), pg_temp.u(101), 'languages', 'Languages', 20);
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery, session_step_minutes, category_id) values
  (pg_temp.u(301), pg_temp.u(101), 'Hatha', 0, 60, 'class', 8, null, null, pg_temp.u(601)),
  (pg_temp.u(302), pg_temp.u(101), 'English lesson', 0, 60, 'appointment', 1, 'on_site', 60, pg_temp.u(602)),
  (pg_temp.u(303), pg_temp.u(101), 'Massage', 0, 60, 'appointment', 1, 'on_site', 60, null),
  (pg_temp.u(304), pg_temp.u(101), 'Online lesson', 0, 60, 'appointment', 1, 'online', 60, pg_temp.u(602));
insert into public.session_rooms (id, workspace_id, name, kind, capacity, retired_at) values
  (pg_temp.u(401), pg_temp.u(101), 'Hall', null, 12, null), (pg_temp.u(402), pg_temp.u(101), 'Classroom', null, 6, null),
  (pg_temp.u(403), pg_temp.u(101), 'Library', null, 6, null), (pg_temp.u(404), pg_temp.u(101), 'Cellar', null, 6, now()),
  (pg_temp.u(405), pg_temp.u(102), 'Elsewhere', null, 6, null);
insert into public.session_practitioners (id, workspace_id, display_name, retired_at) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana', null), (pg_temp.u(502), pg_temp.u(101), 'Ben', null), (pg_temp.u(503), pg_temp.u(101), 'Cleo', null),
  (pg_temp.u(504), pg_temp.u(101), 'Dan', now()), (pg_temp.u(505), pg_temp.u(102), 'Eve', null);
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
select pg_temp.u(101), pg_temp.u(p), pg_temp.u(s) from unnest(array[501, 502, 503]) p, unnest(array[301, 302, 303, 304]) s;
insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, starts, ends)
select pg_temp.u(101), pg_temp.u(p), extract(isodow from pg_temp.d())::int, '09:00', '11:00' from unnest(array[501, 502, 503]) p;

-- ── before: a business without activities ──
select is(pg_temp.times(302, null), 'Ana 09:00,Ana 10:00,Ben 09:00,Ben 10:00,Cleo 09:00,Cleo 10:00',
          'without an activity everybody who gives the lesson is offered');
select is(pg_temp.session(701, 301, 501, 403, '14:00'), 'ok', 'and a class takes any room of the business');

-- ── the order of the rules: the service, its activity, the business ──
create temp table business_rules as
  select public.session_booking_rules(pg_temp.u(101), pg_temp.u(303)) as rules;
create temp table versions as select 'before'::text as at, (public.session_rule_version(pg_temp.u(101), pg_temp.u(302))).version as n;
select is(public.session_booking_rules(pg_temp.u(101), pg_temp.u(302)), (select rules from business_rules),
          'a category that says nothing leaves every rule to the business');
select is((pg_temp.save(1, 901, jsonb_build_object('id', pg_temp.u(602), 'rules',
             '{"cancel_hours": 0, "waiting_list": false, "late_cost": "nothing", "max_places": 3}'::jsonb))::jsonb -> 'rules'),
          '{"opens_days": null, "closes_minutes": null, "cancel_hours": 0, "late_cost": "nothing", "no_show_cost": null, "min_participants": null, "max_places": 3, "waiting_list": false, "promote_until_minutes": null}'::jsonb,
          'the owner gives the activity rules of its own; the others stay empty');
select is(pg_temp.rule(302, 'cancel_hours'), '0', 'a deadline of 0 hours is a rule of the activity, not an empty one');
select is(pg_temp.rule(302, 'waiting_list'), 'false', 'no waiting list is a rule too');
select is(pg_temp.rule(302, 'late_cost'), 'nothing', 'so is what a late cancellation costs');
update public.services set session_cancel_hours = 5, session_waiting_list = true, session_max_places = 0 where id = pg_temp.u(302);
select is(pg_temp.rule(302, 'cancel_hours') || ' ' || pg_temp.rule(302, 'waiting_list') || ' ' || pg_temp.rule(302, 'max_places')
          || ' ' || pg_temp.rule(302, 'late_cost'), '5 true 0 nothing', 'the service goes before its activity, rule by rule');
select is(pg_temp.rule(302, 'opens_days'), (select rules ->> 'opens_days' from business_rules), 'what neither says is the business''s');
select is(public.session_booking_rules(pg_temp.u(101), pg_temp.u(303)), (select rules from business_rules), 'a service of no activity keeps the business''s');
insert into versions select 'after', (public.session_rule_version(pg_temp.u(101), pg_temp.u(302))).version;
select is((select n from versions where at = 'after') - (select n from versions where at = 'before'), 1, 'the rules kept with a booking are a new version');
select is((public.session_rule_version(pg_temp.u(101), pg_temp.u(302))).version, (select n from versions where at = 'after'), 'and the same version while nothing changes');
do $$ begin perform pg_temp.save(1, 902, jsonb_build_object('id', pg_temp.u(602), 'rules', '{"min_participants": 2}'::jsonb)); end $$;
select is((public.session_rule_version(pg_temp.u(101), pg_temp.u(302))).rules ->> 'min_participants', '2', 'a rule of the activity changed is in the next version');
update public.services set session_cancel_hours = null, session_waiting_list = null, session_max_places = null where id = pg_temp.u(302);

-- ── what the command saves ──
select is(pg_temp.save(1, 903, jsonb_build_object('id', pg_temp.u(602), 'variant', 'languages',
            'words', '{"fr": {"sessionTimetablePractitioner": "Professeur"}, "en": {"sessionTimetablePractitioner": "Tutor", "sessionRosterParticipants": "Students"}}'::jsonb,
            'room_ids', jsonb_build_array(pg_temp.u(402), pg_temp.u(403)), 'practitioner_ids', jsonb_build_array(pg_temp.u(502), pg_temp.u(503))))::jsonb
            - 'code' - 'rules' - 'words',
          jsonb_build_object('id', pg_temp.u(602), 'label', 'Languages', 'sort_order', 20, 'built_in', false, 'retired', false, 'variant', 'languages',
            'room_ids', jsonb_build_array(pg_temp.u(402), pg_temp.u(403)), 'practitioner_ids', jsonb_build_array(pg_temp.u(502), pg_temp.u(503))),
          'the kind, the rooms and the teachers are kept and answered; the name and the order stay');
create temp table saved as select to_jsonb(c) - 'label' - 'sort_order' - 'modified_datetime' - 'modified_by_user' as row from public.service_categories c where c.id = pg_temp.u(602);
select is(pg_temp.save(1, 904, jsonb_build_object('id', pg_temp.u(602), 'label', 'Language school', 'sort_order', 30))::jsonb ->> 'label', 'Language school',
          'an app that knows the name and the order alone saves them');
select is((select to_jsonb(c) - 'label' - 'sort_order' - 'modified_datetime' - 'modified_by_user' from public.service_categories c where c.id = pg_temp.u(602)),
          (select row from saved), 'and loses nothing of the activity');
select is((select count(*)::int from public.service_category_rooms where category_id = pg_temp.u(602))
          + (select count(*)::int from public.service_category_practitioners where category_id = pg_temp.u(602)), 4, 'its rooms and teachers neither');
select is(pg_temp.save(1, 904, jsonb_build_object('id', pg_temp.u(602), 'label', 'Language school', 'sort_order', 30))::jsonb ->> 'replayed', 'true',
          'the same request is answered once');
select is(pg_temp.save(1, 905, jsonb_build_object('id', pg_temp.u(602), 'words', '{"en": {"sessionTimetablePractitioner": null}, "de": {"sessionBookingTitle": "Kurse"}}'::jsonb))::jsonb -> 'words',
          '{"fr": {"sessionTimetablePractitioner": "Professeur"}, "en": {"sessionRosterParticipants": "Students"}, "de": {"sessionBookingTitle": "Kurse"}}'::jsonb,
          'a word sent is written, one sent as null is taken away, the others stay');

-- refusals, each with its reason
create function pg_temp.refused(p_field text, p_value jsonb) returns text language sql as $f$
  select pg_temp.save(1, 950, jsonb_build_object('id', pg_temp.u(602), p_field, p_value))
$f$;
select is(pg_temp.refused('variant', '"astrology"'), 'ERR DKX04 variant_unknown', 'a kind of activity nobody knows');
update public.session_variants set active = false where code in ('languages', 'music');
select is(pg_temp.refused('variant', '"music"'), 'ERR DKX04 variant_unknown', 'one that is switched off');
select is(pg_temp.save(1, 906, jsonb_build_object('id', pg_temp.u(602), 'variant', 'languages'))::jsonb ->> 'variant', 'languages', 'the one it has already stays');
update public.session_variants set active = true where code in ('languages', 'music');
select is(pg_temp.refused('words', '{"en": {"legendFree": "Free"}}'), 'ERR DKX04 words_malformed', 'a word that is not one of the sessions');
select is(pg_temp.refused('words', '{"pt": {"sessionBookingTitle": "Aulas"}}'), 'ERR DKX04 words_malformed', 'a language the app does not speak');
select is(pg_temp.refused('words', '{"en": {"sessionBookingTitle": "  "}}'), 'ERR DKX04 words_malformed', 'a blank word');
select is(pg_temp.refused('words', jsonb_build_object('en', jsonb_build_object('sessionBookingTitle', repeat('x', 121)))), 'ERR DKX04 words_malformed', 'a word of more than 120 characters');
select is(pg_temp.refused('words', '["Classes"]'), 'ERR DKX04 words_malformed', 'a list instead of words');
select is(pg_temp.refused('rules', '{"cancel_hours": 721}'), 'ERR DKX04 rules_malformed', 'a rule out of its bounds');
select is(pg_temp.refused('rules', '{"waiting_list": "yes"}'), 'ERR DKX04 rules_malformed', 'a rule of another type');
select is(pg_temp.refused('rules', '{"offer_hold_minutes": 5}'), 'ERR DKX04 rules_malformed', 'a rule that stays the business''s');
select is(pg_temp.refused('room_ids', jsonb_build_array(pg_temp.u(405))), 'ERR DKX04 room_unknown', 'a room of another business');
select is(pg_temp.refused('room_ids', jsonb_build_array(pg_temp.u(404))), 'ERR DKX04 room_unknown', 'a room no longer in use');
select is(pg_temp.refused('room_ids', '["hall"]'), 'ERR DKX04 room_unknown', 'something that is no room');
select is(pg_temp.refused('practitioner_ids', jsonb_build_array(pg_temp.u(505))), 'ERR DKX04 practitioner_unknown', 'a teacher of another business');
select is(pg_temp.refused('practitioner_ids', jsonb_build_array(pg_temp.u(504))), 'ERR DKX04 practitioner_unknown', 'a teacher who has left');
select is(pg_temp.save(2, 951, jsonb_build_object('id', pg_temp.u(602), 'variant', 'music')), 'ERR DKN01', 'a customer saves no activity');
select is(pg_temp.save(3, 952, jsonb_build_object('id', pg_temp.u(602), 'variant', 'music')), 'ERR DKN01', 'nor does another business');
update public.workspaces set feature_flags = feature_flags || '{"sessions": false}' where id = pg_temp.u(101);
select is(pg_temp.refused('room_ids', '[]'), 'ERR DKX04 sessions_off', 'without the sessions there is no activity to save');
select is(pg_temp.save(1, 907, jsonb_build_object('id', pg_temp.u(602), 'label', 'Languages'))::jsonb ->> 'label', 'Languages', 'but the category is still named');
update public.workspaces set feature_flags = feature_flags || '{"sessions": true}' where id = pg_temp.u(101);

-- ── who reads and who writes the rooms and the teachers of an activity ──
select is(pg_temp.run_as(2, 'select (select count(*) from public.service_category_rooms) || '' '' || (select count(*) from public.service_category_practitioners)'),
          '2 2', 'a customer reads them, as the rooms and who gives a service');
select is(pg_temp.run_as(3, 'select (select count(*) from public.service_category_rooms) || '' '' || (select count(*) from public.service_category_practitioners)'),
          '0 0', 'another business reads none');
select is(pg_temp.run_as(1, 'select (select count(*) from public.service_category_rooms) || '' '' || (select count(*) from public.service_category_practitioners)',
                         '{"client_id": "assistant"}'), '0 0', 'nor does an assistant');
select is(pg_temp.run_as(1, format('insert into public.service_category_rooms (workspace_id, category_id, room_id) values (%L, %L, %L) returning ''x''',
            pg_temp.u(101), pg_temp.u(601), pg_temp.u(401))), 'ERR 42501', 'not even the owner writes one beside the command');

-- ── a session inside and outside its activity ──
do $$ begin perform pg_temp.save(1, 908, jsonb_build_object('id', pg_temp.u(601), 'room_ids', jsonb_build_array(pg_temp.u(401)),
                                 'practitioner_ids', jsonb_build_array(pg_temp.u(501)))); end $$;
select is(pg_temp.session(702, 301, 501, 402, '20:00'), 'DKO02 room_activity', 'a class is refused in a room of another activity');
select is(pg_temp.session(702, 301, 502, 401, '20:00'), 'DKO02 practitioner_activity', 'and by a teacher of another activity');
select is(pg_temp.session(702, 301, 501, null, '20:00'), 'ok', 'a class without a room asks for none');
select is(pg_temp.session(703, 302, 502, 401, '16:00'), 'DKO02 room_activity', 'an appointment is held to its activity too');
select is(pg_temp.session(703, 302, 501, 402, '18:00'), 'DKO02 practitioner_activity', 'whoever gives it');
select is(pg_temp.session(703, 302, 502, 402, '16:00'), 'ok', 'and stands inside it');
select is(pg_temp.session(704, 304, 502, null, '18:00'), 'ok', 'an online lesson asks for no room');
select is(pg_temp.change(703, format('room_id = %L', pg_temp.u(401))), 'DKO02 room_activity', 'a session given a room outside is refused');
select is(pg_temp.change(703, format('practitioner_id = %L', pg_temp.u(501))), 'DKO02 practitioner_activity', 'so is one given a teacher outside');
select is(pg_temp.change(702, format('service_id = %L, room_id = %L', pg_temp.u(302), pg_temp.u(402))), 'DKO02 practitioner_activity', 'and one given a service of another activity');

-- what was planned before the activity was narrowed stays: the class of 14:00 stands in the library, outside its activity now
select is(pg_temp.change(701, 'starts_at = starts_at + interval ''5 minutes'', ends_at = ends_at + interval ''5 minutes'''), 'ok', 'a session planned before moves in time');
select is(pg_temp.change(701, 'state = ''cancelled'''), 'ok', 'it can be called off');
select is(pg_temp.change(701, 'state = ''scheduled''') || ' ' || pg_temp.change(701, 'state = ''completed'''), 'ok ok', 'brought back and completed');

-- ── a second teacher and an organiser ──
create function pg_temp.leaders(p_second int, p_role text) returns jsonb language sql as $f$
  select jsonb_build_array(jsonb_build_object('practitioner_id', pg_temp.u(501), 'role', 'teacher'),
                           jsonb_build_object('practitioner_id', pg_temp.u(p_second), 'role', p_role))
$f$;
select is(pg_temp.server(format('select public.session_leaders_given(%L, %L, %L)', pg_temp.u(101), pg_temp.u(301), pg_temp.leaders(502, 'teacher'))),
          'DKO01 leader_activity', 'a second teacher is one of the activity''s');
select is(pg_temp.server(format('select public.session_leaders_given(%L, %L, %L)', pg_temp.u(101), pg_temp.u(301), pg_temp.leaders(502, 'organiser'))),
          'ok', 'an organiser is not asked');
select is(pg_temp.server(format('select public.session_leaders_write(%L, %L)', pg_temp.u(702), pg_temp.leaders(502, 'teacher'))),
          'DKO01 leader_activity', 'nor is a teacher outside written into a class');
select is(pg_temp.server(format('select public.session_leaders_write(%L, %L)', pg_temp.u(702), pg_temp.leaders(502, 'organiser'))), 'ok', 'an organiser is');
do $$ begin
  perform pg_temp.save(1, 909, jsonb_build_object('id', pg_temp.u(601), 'practitioner_ids', null));
  perform public.session_leaders_write(pg_temp.u(702), pg_temp.leaders(503, 'teacher'));
  perform pg_temp.save(1, 910, jsonb_build_object('id', pg_temp.u(601), 'practitioner_ids', jsonb_build_array(pg_temp.u(501))));
end $$;
select is(pg_temp.change(702, 'starts_at = starts_at + interval ''5 minutes'', ends_at = ends_at + interval ''5 minutes'''), 'ok',
          'a class whose second teacher left the activity still moves in time');

-- ── free times and a reassignment ──
select is(pg_temp.times(302, null), 'Ben 09:00,Ben 10:00,Cleo 09:00,Cleo 10:00', 'free times are those of the activity''s teachers');
do $$ begin perform pg_temp.save(1, 911, jsonb_build_object('id', pg_temp.u(602), 'room_ids', jsonb_build_array(pg_temp.u(402)))); end $$;
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state)
values (pg_temp.u(705), pg_temp.u(101), pg_temp.u(303), pg_temp.u(501), pg_temp.u(402), pg_temp.at('09:00'), pg_temp.at('10:00'), 1, 'single', 'scheduled');
select is(pg_temp.times(302, null), 'Ben 10:00,Cleo 10:00', 'and only while one of its rooms is free, whatever other room is');
create temp table booked as select pg_temp.run_as(1, format('select public.book_appointment_once(%L, %L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(920),
  pg_temp.u(302), pg_temp.u(502), pg_temp.at('10:00'), pg_temp.u(202))) as answer;
select is((select room_id from public.sessions where id = (select (answer::jsonb ->> 'session_id')::uuid from booked)), pg_temp.u(402),
          'an appointment is placed in the activity''s room');
create function pg_temp.reassigned(p_req int, p_practitioner int, p_room int) returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.run_as(1, format('select public.appointment_reassign_v1(%L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req),
         (select answer::jsonb ->> 'session_id' from booked), pg_temp.u(p_practitioner), pg_temp.u(p_room)));
  return case when v like '{%' then 'ok' else v end;
end $f$;
select is(pg_temp.reassigned(921, 501, null), 'ERR DKO08 not_delivered', 'it is not reassigned to somebody outside the activity');
select is(pg_temp.reassigned(922, 503, 401), 'ERR DKO08 no_room', 'nor into a room outside it');
select is(pg_temp.reassigned(923, 503, null), 'ok', 'but to another of its teachers');

-- ── emptied, everything is the business's again ──
select is(pg_temp.save(1, 912, jsonb_build_object('id', pg_temp.u(602), 'variant', null, 'words', null, 'rules', null, 'room_ids', '[]'::jsonb, 'practitioner_ids', null))::jsonb
            - 'id' - 'code' - 'label' - 'sort_order' - 'built_in' - 'retired',
          '{"variant": null, "words": {}, "room_ids": [], "practitioner_ids": [], "rules": {"opens_days": null, "closes_minutes": null, "cancel_hours": null, "late_cost": null, "no_show_cost": null, "min_participants": null, "max_places": null, "waiting_list": null, "promote_until_minutes": null}}'::jsonb,
          'null or an empty list empties what the activity said');
select is(public.session_booking_rules(pg_temp.u(101), pg_temp.u(302)), (select rules from business_rules), 'its rules are the business''s');
select is(pg_temp.save(1, 913, '{"label": "Dance", "variant": "dance", "rules": {"opens_days": 14}}')::jsonb ->> 'variant', 'dance', 'a new category starts as an activity');
insert into public.service_category_rooms (workspace_id, category_id, room_id) values (pg_temp.u(101), pg_temp.u(602), pg_temp.u(403));
do $$ begin delete from public.sessions where room_id = pg_temp.u(403); delete from public.session_rooms where id = pg_temp.u(403); end $$;
select is((select count(*)::int from public.service_category_rooms where category_id = pg_temp.u(602)), 0, 'a room that is gone is gone from the activity');

select * from finish();
rollback;
