-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A class put on the timetable in one write (session_first_class_v1): the service, who gives it and an entry for each
-- weekday, or nothing at all. The same request answers the same and makes nothing; the caller becomes a practitioner once;
-- a teacher keeps their hours, services and engagements; nobody writes it without the right to the services, no assistant,
-- not while the sessions are off, and nothing of another business is taken. Rolled back.
begin;
select plan(49);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005466' || lpad(n::text, 4, '0'))::uuid;
$$;
-- [p_sql] as user n (an assistant acting for them with p_agent): its value, or its error with the detail
create function pg_temp.run_as(n int, p_sql text, p_agent boolean default false) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')
    || case when p_agent then '{"client_id": "an-assistant"}'::jsonb else '{}'::jsonb end)::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
-- the Tuesday after today: eight of them lie within the eight weeks the sessions are made ahead
create function pg_temp.tuesday() returns date language sql stable as $$
  select d + (case when extract(isodow from d)::int < 2 then 1 else 9 - extract(isodow from d)::int end)
    from public.workspace_today('00000000-0000-4000-8000-000054660101'::uuid) d;
$$;
create function pg_temp.entry(p_teacher text, p_room uuid, p_more jsonb default '{}') returns jsonb language sql stable as $$
  select jsonb_build_object('practitioner_id', p_teacher, 'room_id', p_room, 'starts_local', '18:30', 'duration_minutes', 60,
    'capacity', 12, 'valid_from', pg_temp.tuesday(), 'valid_until', pg_temp.tuesday() + 49, 'dst_policy', 'earlier') || p_more;
$$;
create function pg_temp.fresh(p_name text, p_more jsonb default '{}') returns jsonb language sql immutable as $$
  select jsonb_build_object('name', p_name, 'price_cents', 1800, 'supply_class', 'general', 'duration_minutes', 60,
    'usual_capacity', 12) || p_more;
$$;
-- one call as user n of business w under request r
create function pg_temp.call(n int, w int, r int, p_service jsonb, p_days jsonb, p_entry jsonb, p_agent boolean default false)
returns text language sql as $$
  select pg_temp.run_as(n, format('select public.session_first_class_v1(%L, %L, %L)', pg_temp.u(w), pg_temp.u(r),
    jsonb_build_object('service', p_service, 'weekdays', p_days, 'entry', p_entry)), p_agent);
$$;
-- how many services, practitioners, entries and sessions business w has
create function pg_temp.held(w int) returns text language sql as $$
  select concat_ws(' ', (select count(*) from public.services where workspace_id = pg_temp.u(w)),
    (select count(*) from public.session_practitioners where workspace_id = pg_temp.u(w)),
    (select count(*) from public.session_timetable_entries where workspace_id = pg_temp.u(w)),
    (select count(*) from public.sessions where workspace_id = pg_temp.u(w)));
$$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'first5466-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 4) n;
insert into public.profiles (id, display_name) values (pg_temp.u(1), 'Mila Soler'), (pg_temp.u(2), 'Tom'), (pg_temp.u(3), 'Nora'), (pg_temp.u(4), '')
on conflict (id) do update set display_name = excluded.display_name;
-- 101 is empty, 102 has teachers and a room, 103 has the sessions off, 104 belongs to somebody else
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
select pg_temp.u(w), 'Studio ' || w, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(case w when 104 then 4 else 1 end),
       jsonb_build_object('services', true, 'sessions', w <> 103) from generate_series(101, 104) w;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(102), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(103), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(104), pg_temp.u(4), true, true, 'active', '2026-01-01'),
  (pg_temp.u(205), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(206), pg_temp.u(101), pg_temp.u(3), true, true, 'active', '2026-01-01'),
  (pg_temp.u(207), pg_temp.u(102), pg_temp.u(3), true, true, 'exited', '2026-01-01');
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(102), 'Yoga', 1500, 60, 'class', 12, 'on_site'),
  (pg_temp.u(302), pg_temp.u(102), 'Pilates', 1500, 60, 'class', 12, 'on_site'),
  (pg_temp.u(303), pg_temp.u(102), 'Mat hire', 200, null, null, null, null),
  (pg_temp.u(304), pg_temp.u(104), 'Theirs', 1500, 60, 'class', 12, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(102), 'Studio 1', 'yoga', 12), (pg_temp.u(404), pg_temp.u(104), 'Theirs', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values
  (pg_temp.u(501), pg_temp.u(102), 'Ana'), (pg_temp.u(504), pg_temp.u(104), 'Zoe');
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values
  (pg_temp.u(502), pg_temp.u(102), 'Mila', pg_temp.u(202));
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(102), pg_temp.u(501), pg_temp.u(301));
insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, starts, ends, available) values
  (pg_temp.u(102), pg_temp.u(501), 2, '08:00', '20:00', true);
insert into public.session_practitioner_engagements (workspace_id, practitioner_id, kind, valid_from) values
  (pg_temp.u(102), pg_temp.u(501), 'owner', '2026-01-01');
insert into public.session_practitioner_travel (workspace_id, practitioner_id, minutes) values (pg_temp.u(102), pg_temp.u(501), 20);
insert into public.vat_rates (id, workspace_id, label, percent) values (pg_temp.u(604), pg_temp.u(104), 'Theirs', 20);

-- ── an empty studio ──
create temp table answers (n int, a text);
insert into answers select 1, pg_temp.call(1, 101, 901, pg_temp.fresh('Vinyasa flow'), '[2]', pg_temp.entry('me', null));
select is(left((select a from answers where n = 1), 3) = 'ERR', false, 'the first class is taken: ' || left((select a from answers where n = 1), 60));
select is(pg_temp.held(101), '1 1 1 8', 'one call makes the service, the practitioner, the entry and eight weeks of sessions');
select is((select concat_ws(' ', name, price_cents, offered_as, usual_capacity, delivery, duration_minutes, supply_class, is_public)
             from public.services where workspace_id = pg_temp.u(101)),
          'Vinyasa flow 1800 class 12 on_site 60 general f', 'the service is a class with its price, places and length');
select is((select display_name || ' ' || coalesce(member_id::text, 'unlinked') from public.session_practitioners where workspace_id = pg_temp.u(101)),
          'Mila Soler ' || pg_temp.u(201), 'the caller is a practitioner under their name, linked to their own member');
select is((select public_consent from public.session_practitioners where workspace_id = pg_temp.u(101)), false,
          'nobody consented to the public page');
select is(coalesce(current_setting('deskilo.role_link', true), ''), '', 'the link is open for that one write only');
select is(pg_temp.run_as(1, format('update public.session_practitioners set member_id = %L where workspace_id = %L returning ''ok''',
            pg_temp.u(205), pg_temp.u(101))), 'ERR DKO01 member_link_elsewhere', 'a link to somebody else is refused afterwards');
select is(pg_temp.run_as(1, format('update public.session_practitioners set member_id = null where workspace_id = %L returning ''ok''',
            pg_temp.u(101))), 'ERR DKO01 member_link_elsewhere', 'and so is taking the link away');
select is((select count(*)::int from public.sessions where workspace_id = pg_temp.u(101) and offered_price_minor = 1800), 8,
          'every session costs 1800');
select is((select count(*)::int from public.sessions where workspace_id = pg_temp.u(101)
             and to_char(starts_at at time zone 'Europe/Paris', 'ID HH24:MI') = '2 18:30' and room_id is null), 8,
          'they are on Tuesdays at 18:30, without a room');
select is(pg_temp.call(1, 101, 901, pg_temp.fresh('Vinyasa flow'), '[2]', pg_temp.entry('me', null)), (select a from answers where n = 1),
          'the same request answers the same');
select is(pg_temp.held(101), '1 1 1 8', 'and makes nothing');
select is(pg_temp.call(1, 101, 901, pg_temp.fresh('Another name'), '[2]', pg_temp.entry('me', null)), 'ERR DKG07',
          'the same request with other content is refused');
insert into answers select 2, pg_temp.call(1, 101, 902, pg_temp.fresh('Yin'), '[4]', pg_temp.entry('me', null));
select is(pg_temp.held(101), '2 1 2 15', 'the second class of the caller makes no second practitioner');
select is((select (a::jsonb ->> 'practitioner_id') from answers where n = 2), (select (a::jsonb ->> 'practitioner_id') from answers where n = 1),
          'it is the same practitioner');
select is((select a::jsonb -> 'practitioner_made' from answers where n = 2), 'null'::jsonb, 'and the answer says nobody was made');

-- (from a Tuesday to a Tuesday lie eight Tuesdays and seven Thursdays)
-- ── nothing of a refused class stays ──
select is(pg_temp.call(1, 101, 903, pg_temp.fresh('Clash'), '[2]', pg_temp.entry('me', null)) like 'ERR DKO02 %', true,
          'the caller is taken at that hour already');
select is(pg_temp.held(101), '2 1 2 15', 'a refused entry leaves no service and no entry');
select is(pg_temp.call(1, 101, 904, pg_temp.fresh('Clash'), '[1, 4]', pg_temp.entry('me', null)) like 'ERR DKO02 %', true,
          'Monday is free, Thursday is taken');
select is(pg_temp.held(101), '2 1 2 15', 'a clash on the second weekday leaves nothing of the first');
select is(pg_temp.call(4, 104, 905, pg_temp.fresh('Nameless'), '[2]', pg_temp.entry('me', null)), 'ERR DKO01 practitioner_name_missing',
          'an account without a name gives no class');
select is(pg_temp.held(104), '1 1 0 0', 'and leaves no service');
select is(pg_temp.call(1, 101, 906, pg_temp.fresh(' '), '[1]', pg_temp.entry('me', null)), 'ERR 22023', 'a class has a name');
select is(pg_temp.call(1, 101, 907, pg_temp.fresh('Twice'), '[1, 1]', pg_temp.entry('me', null)), 'ERR DKO01 weekdays_malformed', 'a weekday is named once');
select is(pg_temp.call(1, 101, 908, pg_temp.fresh('Never'), '[]', pg_temp.entry('me', null)), 'ERR DKO01 weekdays_malformed', 'and at least one is named');

-- ── a teacher and a class that exist ──
select isnt(left(pg_temp.call(1, 102, 911, jsonb_build_object('id', pg_temp.u(302)), '[2, 4]', pg_temp.entry(pg_temp.u(501)::text, pg_temp.u(401))), 3), 'ERR',
          'Ana gives a class she did not give');
select is(pg_temp.held(102), '3 2 2 15', 'two weekdays make two entries, and nothing else is new');
select is((select string_agg(s.name, ', ' order by s.name) from public.session_practitioner_services ps join public.services s on s.id = ps.service_id
            where ps.practitioner_id = pg_temp.u(501)), 'Pilates, Yoga', 'she gives it from now on, and what she gave before');
select is((select concat_ws(' ', (select count(*) from public.session_practitioner_hours where practitioner_id = pg_temp.u(501)),
             (select count(*) from public.session_practitioner_engagements where practitioner_id = pg_temp.u(501)),
             (select minutes from public.session_practitioner_travel where practitioner_id = pg_temp.u(501)))),
          '1 1 20', 'her hours, her engagement and her travel minutes stay');
select is((select revision > 1 from public.session_practitioners where id = pg_temp.u(501)), true,
          'a sheet of hers read before is not saved over it');
select isnt(left(pg_temp.call(1, 102, 912, pg_temp.fresh('Aerial'), '[5]', pg_temp.entry('me', null, jsonb_build_object('leaders',
             jsonb_build_array(jsonb_build_object('practitioner_id', 'me', 'role', 'teacher'),
                               jsonb_build_object('practitioner_id', pg_temp.u(501), 'role', 'teacher'))))), 3), 'ERR',
          'the caller leads a new class with Ana');
select is((select count(*)::int from public.session_practitioner_services ps join public.services s on s.id = ps.service_id
            where s.name = 'Aerial' and ps.practitioner_id in (pg_temp.u(501), pg_temp.u(502))), 2,
          'the caller linked to a member is found, and both give the class');
select is((select count(*)::int from public.session_practitioners where workspace_id = pg_temp.u(102)), 2, 'nobody is made twice');

-- ── whose teacher it is ──
update public.profiles set display_name = 'Mila S.' where id = pg_temp.u(1);
select isnt(left(pg_temp.call(1, 101, 913, pg_temp.fresh('Morning'), '[1]', pg_temp.entry('me', null)), 3), 'ERR',
          'the caller, who goes by another name now, gives one more class');
select is((select count(*)::int from public.session_practitioners where workspace_id = pg_temp.u(101)), 1, 'as the linked teacher they are');
select isnt(left(pg_temp.call(3, 101, 914, pg_temp.fresh('Evening'), '[2]', pg_temp.entry('me', null)), 3), 'ERR',
          'a second manager gives their first class');
select is((select string_agg(display_name || ' ' || coalesce(member_id::text, 'unlinked') || ' ' || public_consent, ', ' order by display_name)
             from public.session_practitioners where workspace_id = pg_temp.u(101)),
          format('Mila Soler %s false, Nora %s false', pg_temp.u(201), pg_temp.u(206)), 'and is a teacher of their own');
update public.profiles set display_name = 'Paul' where id = pg_temp.u(4);
do $$ begin
  perform pg_temp.run_as(4, format('insert into public.session_practitioners (workspace_id, display_name) values (%L, ''Paul'') returning ''ok''', pg_temp.u(104)));
end $$;
select isnt(left(pg_temp.call(4, 104, 915, pg_temp.fresh('Noon'), '[3]', pg_temp.entry('me', null)), 3), 'ERR',
          'whoever wrote themselves down before gives a class');
select is((select string_agg(display_name || ' ' || coalesce(member_id::text, 'unlinked'), ', ' order by display_name)
             from public.session_practitioners where workspace_id = pg_temp.u(104)), 'Paul unlinked, Zoe unlinked',
          'and a teacher who was there already stays as they were');

-- ── refused ──
select is(pg_temp.call(3, 102, 920, pg_temp.fresh('No'), '[1]', pg_temp.entry('me', null)), 'ERR DKN01',
          'a manager who left has no rights here, so no teacher is ever made without a member');
select is(pg_temp.call(4, 101, 921, pg_temp.fresh('No'), '[1]', pg_temp.entry('me', null)), 'ERR DKN01', 'a stranger');
select is(pg_temp.call(2, 101, 922, pg_temp.fresh('No'), '[1]', pg_temp.entry('me', null)), 'ERR DKN01', 'a member without the right');
select is(pg_temp.call(1, 101, 923, pg_temp.fresh('No'), '[1]', pg_temp.entry('me', null), true), 'ERR DKN01', 'the assistant');
select is(pg_temp.call(1, 103, 924, pg_temp.fresh('No'), '[1]', pg_temp.entry('me', null)), 'ERR DKN01', 'the sessions are off');
select is(pg_temp.call(1, 102, 925, jsonb_build_object('id', pg_temp.u(303)), '[1]', pg_temp.entry('me', null)), 'ERR DKO01 service_not_offered',
          'a service that is no class');
select is(pg_temp.call(1, 102, 926, jsonb_build_object('id', pg_temp.u(304)), '[1]', pg_temp.entry('me', null)), 'ERR DKO01 service_not_offered',
          'a service of another business');
select is(pg_temp.call(1, 102, 927, pg_temp.fresh('No'), '[1]', pg_temp.entry(pg_temp.u(504)::text, null)), 'ERR DKO01 practitioner_unknown',
          'a teacher of another business');
select is(left(pg_temp.call(1, 102, 928, pg_temp.fresh('No'), '[1]', pg_temp.entry('me', pg_temp.u(404))), 3), 'ERR', 'a room of another business');
select is(pg_temp.call(1, 102, 929, pg_temp.fresh('No', jsonb_build_object('vat_rate_id', pg_temp.u(604))), '[1]', pg_temp.entry('me', null)) like 'ERR % %vat_rate_unknown%', true,
          'a VAT rate of another business');
select * from finish();
rollback;
