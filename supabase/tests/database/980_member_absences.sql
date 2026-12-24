-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A person's absence, asked for or urgent.
--   * The five commands act once per request id, for oneself or by manageMembers for someone; who decides a request is the
--     validation policy of member_absence.
--   * Approved and in force, an absence takes the person's open hours; requested, withdrawn and declined it takes nothing.
--   * The classes stay as they are, also the weekly ones made later; absence_sessions_v1 lists those it touches, and only
--     session_exception_save refuses a date or a person put onto a time away.
--   * The kind is answered by absence_kind_v1 and by the person's own export, and by nothing else. Rolled back.
begin;
select plan(91);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00051100' || lpad(n::text, 4, '0'))::uuid;
$$;
-- as person n: the statement's text, or the refusal's state and its reason or plain detail
create function pg_temp.run_as(n int, p_sql text, p_more jsonb default '{}') returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')
                                            || p_more)::text, true);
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
-- a command's answer kept as the setting t.<key>; its field, or the refusal
create function pg_temp.keep(p_key text, n int, p_sql text, p_more jsonb default '{}') returns void language sql as $f$
  select set_config('t.' || p_key, pg_temp.run_as(n, p_sql, p_more), true)
$f$;
create function pg_temp.got(p_key text, p_field text) returns text language sql as $f$
  select case when current_setting('t.' || p_key) like 'ERR%' then current_setting('t.' || p_key)
              else current_setting('t.' || p_key)::jsonb ->> p_field end
$f$;
create function pg_temp.ask(p_key text, n int, r int, p_kind text, p_from date, p_to date, p_part text default 'day', p_for int default null)
returns void language sql as $f$
  select pg_temp.keep(p_key, n, format('select public.absence_request_v1(%L, %L, %L, %L, %L, %L, %L)::text', pg_temp.u(101),
                                       pg_temp.u(r), p_kind, p_from, p_to, p_part, pg_temp.u(p_for)))
$f$;
create function pg_temp.report(p_key text, n int, r int, p_kind text, p_for int default null) returns void language sql as $f$
  select pg_temp.keep(p_key, n, format('select public.absence_report_v1(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(r),
                                       p_kind, pg_temp.u(p_for)))
$f$;
-- withdraw or return the absence kept as p_of
create function pg_temp.act(p_key text, n int, r int, p_command text, p_of text) returns void language sql as $f$
  select pg_temp.keep(p_key, n, format('select public.absence_%s_v1(%L, %L, %L)::text', p_command, pg_temp.u(101), pg_temp.u(r),
                                       pg_temp.got(p_of, 'absence_id')))
$f$;
create function pg_temp.extend(p_key text, n int, r int, p_of text, p_until date) returns void language sql as $f$
  select pg_temp.keep(p_key, n, format('select public.absence_extend_v1(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(r),
                                       pg_temp.got(p_of, 'absence_id'), p_until))
$f$;
create function pg_temp.decide(n int, p_of text, p_yes boolean) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.respond_to_event(%L, %L)::text', pg_temp.got(p_of, 'event_id'), p_yes))
$f$;
create function pg_temp.state(p_of text) returns text language sql as $f$
  select a.state from public.member_absences a where a.id = pg_temp.got(p_of, 'absence_id')::uuid
$f$;
create function pg_temp.kind(n int, p_of text, p_more jsonb default '{}') returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.absence_kind_v1(%L, %L) ->> ''kind''', pg_temp.u(101), pg_temp.got(p_of, 'absence_id')), p_more)
$f$;
create function pg_temp.touched(n int, p_of text, p_more jsonb default '{}') returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.absence_sessions_v1(%L, %L)::text', pg_temp.u(101), pg_temp.got(p_of, 'absence_id')), p_more)
$f$;
-- one field of every session an absence touches, in their order
create function pg_temp.each(p_answer text, p_field text) returns text language sql as $f$
  select coalesce(string_agg(x ->> p_field, ',' order by o), 'none')
    from jsonb_array_elements(p_answer::jsonb -> 'sessions') with ordinality y(x, o)
$f$;
-- a wall time of the business
create function pg_temp.at(p_day date, p_time time) returns timestamptz language sql as $f$
  select (p_day + p_time) at time zone 'Europe/Paris'
$f$;
-- whether Dalia is open at a time
create function pg_temp.open(p_day date, p_from time, p_to time) returns boolean language sql as $f$
  select public.session_practitioner_works(pg_temp.u(101), pg_temp.u(501), pg_temp.at(p_day, p_from), pg_temp.at(p_day, p_to))
$f$;
create function pg_temp.d(p_key text) returns date language sql as $f$ select current_setting('t.' || p_key)::date $f$;
create function pg_temp.exception(n int, p_day date, p_change jsonb) returns text language sql as $f$
  select pg_temp.run_as(n, format('select (public.session_exception_save(%L, %L, %s, %L, %L) ->> ''revision'' is not null)::text',
    pg_temp.u(101), e.id, e.revision, p_day, p_change))
    from public.session_timetable_entries e where e.workspace_id = pg_temp.u(101) and e.valid_from = pg_temp.d('monday')
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 the owner; 2 Dalia (teaches); 3 Eva (teaches); 4 Ada (books); 5 Paul (administrator: plans, manages the members);
-- 6 a stranger; 7 Rosa (works here, gives no class)
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'abs5110-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 7) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions, booking_rules) values
  (pg_temp.u(101), 'Studio Away', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "sessions": true, "memberAbsences": true, "sessionAppointments": true}',
   '{"member": ["makeReservations", "viewRoster"]}', '{"open_weekdays": [1, 2, 3, 4, 5, 6, 7]}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n in (1, 5), 'active', '2026-01-01'
  from unnest(array[1, 2, 3, 4, 5, 7]) n;
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 0, 60, 'class', 12, 'online');
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values
  (pg_temp.u(501), pg_temp.u(101), 'Dalia', pg_temp.u(202)), (pg_temp.u(502), pg_temp.u(101), 'Eva', pg_temp.u(203)),
  (pg_temp.u(503), pg_temp.u(101), 'Guest', null);
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
select pg_temp.u(101), pg_temp.u(500 + n), pg_temp.u(301) from generate_series(1, 3) n;
-- Dalia works 9 to 12 and 13 to 18 on six days: eight hours, half of them are over at 14. Never on a Sunday
insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, starts, ends, available)
select pg_temp.u(101), pg_temp.u(501), d, h.a, h.b, true from generate_series(1, 6) d,
       (values (time '09:00', time '12:00'), (time '13:00', time '18:00')) h(a, b);
-- the Monday after next; and the next Sunday on which the clocks change, a month ahead at least
do $setup$
declare v_monday date := (date_trunc('week', now() at time zone 'Europe/Paris')::date) + 14; v_change date;
begin
  perform set_config('t.today', public.workspace_today(pg_temp.u(101))::text, true);
  perform set_config('t.monday', v_monday::text, true);
  select d into v_change from generate_series(v_monday + 6, v_monday + 400, interval '7 days') g(x), lateral (select x::date as d) y
   where pg_temp.at(d + 1, '00:00') - pg_temp.at(d, '00:00') <> interval '24 hours' order by d limit 1;
  perform set_config('t.change', v_change::text, true);
end $setup$;
-- on that Monday: 701 at 10 and 702 at 14 with Dalia, 703 at 16 with Eva and Dalia as second teacher, 704 at 17 with Eva and
-- Dalia organising; 705 in half an hour, for twelve
insert into public.sessions (id, workspace_id, service_id, practitioner_id, starts_at, ends_at, capacity, origin, state)
select pg_temp.u(s.id), pg_temp.u(101), pg_temp.u(301), pg_temp.u(s.who), s.at, s.at + interval '1 hour', 12, 'single', 'scheduled'
  from (values (701, 501, pg_temp.at(pg_temp.d('monday'), '10:00')), (702, 501, pg_temp.at(pg_temp.d('monday'), '14:00')),
               (703, 502, pg_temp.at(pg_temp.d('monday'), '16:00')), (704, 502, pg_temp.at(pg_temp.d('monday'), '17:00')),
               (705, 501, now() + interval '30 minutes')) s(id, who, at);
do $$ begin
  perform public.session_leaders_write(pg_temp.u(703), jsonb_build_array(
    jsonb_build_object('practitioner_id', pg_temp.u(502), 'role', 'teacher'), jsonb_build_object('practitioner_id', pg_temp.u(501), 'role', 'teacher')));
  perform public.session_leaders_write(pg_temp.u(704), jsonb_build_array(
    jsonb_build_object('practitioner_id', pg_temp.u(502), 'role', 'teacher'), jsonb_build_object('practitioner_id', pg_temp.u(501), 'role', 'organiser')));
end $$;
insert into public.session_bookings (workspace_id, session_id, member_id, state) values
  (pg_temp.u(101), pg_temp.u(702), pg_temp.u(204), 'booked'), (pg_temp.u(101), pg_temp.u(705), pg_temp.u(204), 'booked');

-- ── the feature, and who may ask ────────────────────────────────────────────────────────────────────────────────────
select is((select r.default_on from public.feature_registry_entries r where r.feature_key = 'memberAbsences'), false, 'the feature is off until a business turns it on');
select pg_temp.ask('stranger', 6, 901, 'leave', pg_temp.d('monday'), pg_temp.d('monday'));
select is(pg_temp.got('stranger', 'state'), 'ERR DKN01 member', 'a stranger asks nothing');
select pg_temp.ask('for_her', 3, 902, 'leave', pg_temp.d('monday'), pg_temp.d('monday'), 'day', 202);
select is(pg_temp.got('for_her', 'state'), 'ERR DKO19 unknown', 'a colleague does not ask for Dalia');
select pg_temp.keep('robot', 2, format('select public.absence_report_v1(%L, %L, ''sick'')::text', pg_temp.u(101), pg_temp.u(903)), '{"client_id": "assistant"}');
select is(pg_temp.got('robot', 'state'), 'ERR DKN01', 'an assistant reports nothing');
select pg_temp.ask('odd', 2, 904, 'flu', pg_temp.d('monday'), pg_temp.d('monday'));
select is(pg_temp.got('odd', 'state'), 'ERR DKO19 kind', 'the kind is one of the short list');
select pg_temp.ask('back', 2, 905, 'leave', pg_temp.d('monday'), pg_temp.d('monday') - 1);
select is(pg_temp.got('back', 'state'), 'ERR DKO19 dates', 'the last day is not before the first');
select pg_temp.ask('gone', 2, 906, 'leave', '2026-01-05', '2026-01-06');
select is(pg_temp.got('gone', 'state'), 'ERR DKO19 past', 'time that is over is not asked for');
select pg_temp.ask('sunday', 2, 907, 'leave', pg_temp.d('monday') + 6, pg_temp.d('monday') + 6, 'morning');
select is(pg_temp.got('sunday', 'state'), 'ERR DKO19 no_hours', 'a day without hours has no half');

-- ── half a day, asked and approved ──────────────────────────────────────────────────────────────────────────────────
select pg_temp.ask('half', 2, 910, 'leave', pg_temp.d('monday'), pg_temp.d('monday'), 'morning');
select is(pg_temp.got('half', 'state'), 'requested', 'Dalia asks for a morning');
select is(pg_temp.got('half', 'ends_at')::timestamptz, pg_temp.at(pg_temp.d('monday'), '14:00'), 'it ends when half of her hours of that day are over');
select is(pg_temp.got('half', 'kind'), null, 'the answer names no kind');
select ok(pg_temp.open(pg_temp.d('monday'), '10:00', '11:00'), 'a request takes nothing');
select is(pg_temp.each(pg_temp.touched(5, 'half'), 'session_id'), pg_temp.u(701)::text, 'who decides sees the class at risk; the one that begins as she is back is not touched');
select is(pg_temp.kind(5, 'half'), 'leave', 'who may decide reads the kind');
select is(pg_temp.kind(2, 'half'), 'leave', 'and so does she');
select is(pg_temp.kind(3, 'half'), 'ERR DKO19 unknown', 'a colleague is told there is no such absence');
select is(pg_temp.run_as(3, format('select public.absence_kind_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(999))), 'ERR DKO19 unknown', 'in the words of one that does not exist');
select is(pg_temp.kind(4, 'half') || pg_temp.kind(6, 'half'), 'ERR DKO19 unknownERR DKN01 member', 'nor does a customer or a stranger');
select is(pg_temp.kind(1, 'half', '{"client_id": "assistant"}'), 'ERR DKN01', 'nor an assistant of the owner');
select is(pg_temp.decide(2, 'half', true), 'ERR DKN01', 'she does not decide her own');
select is(pg_temp.decide(5, 'half', true), '', 'Paul approves');
select is(pg_temp.state('half'), 'approved', 'the absence is approved');
select ok(not pg_temp.open(pg_temp.d('monday'), '10:00', '11:00') and pg_temp.open(pg_temp.d('monday'), '14:00', '15:00'), 'her morning is taken, her afternoon is not');
select is((select state from public.sessions where id = pg_temp.u(701)), 'scheduled', 'the class of that morning stays');

-- ── a replay ────────────────────────────────────────────────────────────────────────────────────────────────────────
select pg_temp.ask('again', 2, 910, 'leave', pg_temp.d('monday'), pg_temp.d('monday'), 'morning');
select is(pg_temp.got('again', 'absence_id') || pg_temp.got('again', 'replayed'), pg_temp.got('half', 'absence_id') || 'true', 'the same request answers the first absence');
select pg_temp.ask('other', 2, 910, 'sick', pg_temp.d('monday'), pg_temp.d('monday'), 'morning');
select is(pg_temp.got('other', 'state'), 'ERR DKG30', 'another kind is another request');
select is((select count(*)::int from public.member_absences where workspace_id = pg_temp.u(101)), 1, 'one absence was kept');

-- ── a whole day: every role she has ─────────────────────────────────────────────────────────────────────────────────
select pg_temp.ask('day', 2, 911, 'other', pg_temp.d('monday'), pg_temp.d('monday'));
select is(pg_temp.each(pg_temp.touched(5, 'day'), 'role'), 'teacher,teacher,teacher,organiser', 'a class she teaches with somebody and one she organises are touched');
select is(pg_temp.each(pg_temp.touched(5, 'day'), 'other_teacher'), 'false,false,true,true', 'each says whether another teacher remains');
select is(pg_temp.each(pg_temp.touched(5, 'day'), 'booked'), '0,1,0,0', 'and how many people booked');
select is((pg_temp.touched(5, 'day')::jsonb -> 'sessions' -> 1 -> 'people' -> 0 ->> 'member_id'), pg_temp.u(204)::text, 'and who they are');
select is(pg_temp.touched(3, 'day') || pg_temp.touched(4, 'day'), 'ERR DKO19 unknownERR DKO19 unknown', 'a colleague and a customer read no such list');
select is(pg_temp.touched(1, 'day', '{"client_id": "assistant"}'), 'ERR DKN01', 'nor does an assistant');

-- ── withdrawn and declined ──────────────────────────────────────────────────────────────────────────────────────────
select pg_temp.act('day_off', 2, 912, 'withdraw', 'day');
select is(pg_temp.state('day') || (select e.status from public.events e where e.id = pg_temp.got('day', 'event_id')::uuid), 'withdrawnwithdrawn', 'withdrawn, with its request');
select is(pg_temp.each(pg_temp.touched(2, 'day'), 'role'), 'none', 'it touches nothing any more');
select pg_temp.ask('no', 2, 913, 'leave', pg_temp.d('monday') + 1, pg_temp.d('monday') + 1);
select is(pg_temp.decide(1, 'no', false), '', 'the owner declines');
select is(pg_temp.state('no'), 'declined', 'declined');
select ok(pg_temp.open(pg_temp.d('monday') + 1, '10:00', '11:00'), 'and she is open that day');
select pg_temp.ask('mail', 2, 914, 'leave', pg_temp.d('monday') + 1, pg_temp.d('monday') + 1);
select is(pg_temp.run_as(2, format('select public.withdraw_event_v1(%L, %L, %L) ->> ''status''', pg_temp.u(101), pg_temp.u(915), pg_temp.got('mail', 'event_id'))),
          'withdrawn', 'the request is withdrawn where every request is');
select is(pg_temp.state('mail'), 'withdrawn', 'and the absence with it');
select pg_temp.ask('silent', 2, 916, 'leave', pg_temp.d('monday') + 1, pg_temp.d('monday') + 1);
do $$ begin
  update public.events set status = 'expired', decided_at = now() where id = pg_temp.got('silent', 'event_id')::uuid;
end $$;
select is(pg_temp.state('silent'), 'declined', 'a request nobody answered is not an approval');

-- ── overlapping, one ending early ───────────────────────────────────────────────────────────────────────────────────
select pg_temp.report('sick', 2, 920, 'sick');
select is(pg_temp.got('sick', 'state'), 'in_force', 'reported just before a class, she is away at once');
select is(pg_temp.got('sick', 'ends_at'), null, 'with no end');
select is(pg_temp.got('sick', 'review_on')::date, (now() at time zone 'Europe/Paris')::date + 1, 'looked at again on the next open day');
select is(split_part(pg_temp.each(pg_temp.touched(5, 'sick'), 'session_id'), ',', 1), pg_temp.u(705)::text, 'the class in half an hour is touched');
select is(pg_temp.touched(5, 'sick')::jsonb -> 'sessions' -> 0 ->> 'booked', '1', 'with the person booked');
select ok(not pg_temp.open(pg_temp.d('monday'), '14:00', '15:00'), 'she is away in two weeks as well');
select is(pg_temp.kind(5, 'sick'), 'sick', 'who would decide reads the kind of a report');
select pg_temp.extend('longer', 2, 921, 'sick', pg_temp.d('monday'));
select is(pg_temp.got('longer', 'review_on')::date, pg_temp.d('monday'), 'extended, it is looked at later');
select pg_temp.act('well', 2, 922, 'return', 'sick');
select is(pg_temp.state('sick'), 'ended', 'she is back');
select ok(pg_temp.open(pg_temp.d('monday'), '14:00', '15:00') and not pg_temp.open(pg_temp.d('monday'), '10:00', '11:00'), 'only the time no other absence covers is free again');
select pg_temp.act('twice', 2, 923, 'return', 'sick');
select is(pg_temp.got('twice', 'state'), 'ERR DKO19 over', 'one returns once');
select pg_temp.act('early', 2, 924, 'return', 'half');
select is(pg_temp.got('early', 'state'), 'ERR DKO19 not_begun', 'nobody returns from an absence to come');

-- ── longer than approved ────────────────────────────────────────────────────────────────────────────────────────────
select pg_temp.extend('more', 2, 925, 'half', pg_temp.d('monday') + 1);
select ok(pg_temp.got('more', 'state') = 'approved' and pg_temp.open(pg_temp.d('monday') + 1, '10:00', '11:00'), 'more days are asked for, not taken');
-- a class on the day only asked for; while it waits, a member may plan the timetable without managing the members
do $$ begin
  insert into public.sessions (id, workspace_id, service_id, practitioner_id, starts_at, ends_at, capacity, origin, state)
  values (pg_temp.u(706), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.at(pg_temp.d('monday') + 1, '10:00'),
          pg_temp.at(pg_temp.d('monday') + 1, '11:00'), 12, 'single', 'scheduled');
  update public.workspaces set role_permissions = '{"member": ["makeReservations", "viewRoster", "manageServices"]}' where id = pg_temp.u(101);
end $$;
select is(pg_temp.each(pg_temp.touched(3, 'half'), 'session_id'), pg_temp.u(701)::text, 'a planner sees the classes of the approved time, not of days only asked for');
select is((pg_temp.touched(3, 'half')::jsonb ->> 'ends_at')::timestamptz, (select a.ends_at from public.member_absences a where a.id = pg_temp.got('half', 'absence_id')::uuid), 'and the approved end');
select ok(pg_temp.each(pg_temp.touched(2, 'half'), 'session_id') like '%' || pg_temp.u(706)
          and (pg_temp.touched(2, 'half')::jsonb ->> 'ends_at')::timestamptz > (pg_temp.touched(3, 'half')::jsonb ->> 'ends_at')::timestamptz, 'she sees both, as whoever decides does');
do $$ begin
  update public.workspaces set role_permissions = '{"member": ["makeReservations", "viewRoster"]}' where id = pg_temp.u(101);
  delete from public.sessions where id = pg_temp.u(706);
end $$;
select is(pg_temp.decide(5, 'more', true), '', 'Paul approves them');
select ok(not pg_temp.open(pg_temp.d('monday') + 1, '10:00', '11:00'), 'then they are hers');
select pg_temp.act('stay', 2, 926, 'withdraw', 'half');
select ok(pg_temp.state('half') = 'withdrawn' and pg_temp.open(pg_temp.d('monday'), '10:00', '11:00'), 'an approved absence to come is given back');

-- ── by manageMembers for someone, and a person who gives no class ───────────────────────────────────────────────────
select pg_temp.report('rosa', 5, 930, 'sick', 207);
select is(pg_temp.got('rosa', 'state') || pg_temp.each(pg_temp.touched(5, 'rosa'), 'role'), 'in_forcenone', 'Rosa gives no class: her absence stands and touches nothing');
select is(pg_temp.kind(7, 'rosa') || pg_temp.kind(1, 'rosa'), 'sicksick', 'she and the owner read its kind');
select is(pg_temp.kind(5, 'rosa'), 'ERR DKO19 unknown', 'who reported it for her does not decide it');

-- ── a weekly class over a change of the clocks ──────────────────────────────────────────────────────────────────────
do $$
declare v_entry uuid;
begin
  perform pg_temp.keep('weekly', 1, format('select public.session_entry_save(%L, null, null, %L)::text', pg_temp.u(101), jsonb_build_object(
    'service_id', pg_temp.u(301), 'practitioner_id', pg_temp.u(501), 'weekday', 7, 'starts_local', '22:30', 'valid_from', pg_temp.d('monday'))));
  select id into v_entry from public.session_timetable_entries where workspace_id = pg_temp.u(101);
  perform pg_temp.ask('clocks', 2, 940, 'leave', pg_temp.d('change'), pg_temp.d('change'));
  perform pg_temp.decide(5, 'clocks', true);
  perform public.session_generate(v_entry, pg_temp.d('change') + 14);
end $$;
select isnt(pg_temp.got('clocks', 'ends_at')::timestamptz - pg_temp.got('clocks', 'starts_at')::timestamptz, interval '24 hours', 'the day the clocks change is as long as it is');
select is((select count(*)::int from public.sessions where entry_id is not null and workspace_id = pg_temp.u(101)
             and recurrence_date between pg_temp.d('change') - 7 and pg_temp.d('change') + 7 and state = 'scheduled'), 3, 'the class is still made every week');
select is(pg_temp.each(pg_temp.touched(5, 'clocks'), 'session_id'), (select id::text from public.sessions where workspace_id = pg_temp.u(101) and recurrence_date = pg_temp.d('change')),
          'only the date of the absence is listed');

-- ── one date of the timetable ───────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.exception(1, pg_temp.d('change'), '{"kind": "places", "capacity": 6}'), 'true', 'more or fewer places pass on a day she is away');
select is(pg_temp.exception(1, pg_temp.d('change') - 7, jsonb_build_object('kind', 'moved', 'moved_to_date', pg_temp.d('change'), 'moved_to_time', '08:00')), 'ERR DKO02 practitioner_away', 'a date is not moved to a day she is away');
select is(pg_temp.exception(1, pg_temp.d('change'), jsonb_build_object('kind', 'restaffed', 'practitioner_id', pg_temp.u(502))), 'true', 'Eva takes the class');
select is(pg_temp.exception(1, pg_temp.d('change'), jsonb_build_object('kind', 'restaffed', 'practitioner_id', pg_temp.u(501))), 'ERR DKO02 practitioner_away', 'Dalia is not put back onto it');
select is(pg_temp.exception(1, pg_temp.d('change'), jsonb_build_object('kind', 'restaffed', 'practitioner_id', pg_temp.u(502), 'leaders', jsonb_build_array(
    jsonb_build_object('practitioner_id', pg_temp.u(502), 'role', 'teacher'), jsonb_build_object('practitioner_id', pg_temp.u(501), 'role', 'organiser')))), 'ERR DKO02 practitioner_away', 'nor beside Eva');
select is(pg_temp.exception(1, pg_temp.d('change'), jsonb_build_object('kind', 'moved', 'moved_to_date', pg_temp.d('change') + 1, 'moved_to_time', '22:30', 'practitioner_id', pg_temp.u(501))), 'true', 'the day after she gives it again');

-- ── the kind is nowhere else ────────────────────────────────────────────────────────────────────────────────────────
select pg_temp.report('flu', 2, 950, 'sick');
select ok(pg_temp.run_as(2, format('select public.session_substitute_request_v1(%L, %L, %L, '''')::text', pg_temp.u(101), pg_temp.u(705), pg_temp.u(951))) like '%"pending": true%', 'she asks for a substitute');
select is(pg_temp.run_as(1, 'select count(*) from public.member_absences') , 'ERR 42501', 'no one reads the table itself');
select is((select count(*)::int from public.events e where e.workspace_id = pg_temp.u(101) and (e.payload::text ~ '"(sick|leave|other)"' or e.payload ? 'kind')), 0, 'no request and no notice names a kind');
select is((select count(*)::int from public.command_request c where c.workspace_id = pg_temp.u(101) and c.outcome::text ~ '"(sick|leave|other|kind)"'), 0, 'nor does an answer kept');
do $$ begin
  delete from public.validation_policies where workspace_id = pg_temp.u(101) and event_type = 'member_absence';
  insert into public.validation_policies (workspace_id, event_type, required_count, admins_may_validate, owner_required, validator_scope,
                                          eligible_admin_ids, sequential)
  values (pg_temp.u(101), 'member_absence', 1, true, false, 'listed', array[pg_temp.u(201)], false);
end $$;
select is(pg_temp.kind(5, 'flu') || pg_temp.kind(1, 'flu'), 'ERR DKO19 unknownsick', 'the policy as it stands says who reads it: the owner alone now');
-- what each person can read of these days, put together: the roster, the sessions, the absences, the requests, the feed's
-- sessions, the export of their own data
create function pg_temp.reads(n int, p_more jsonb default '{}') returns text language sql as $f$
  select string_agg(pg_temp.run_as(n, format(q, pg_temp.u(101)), p_more), ' ') from unnest(array[
    'select public.session_my_day_v1(%L, now(), now() + interval ''6 days'', false)::text',
    'select public.absences_v1(%L, current_setting(''t.today'')::date, current_setting(''t.today'')::date + 40)::text',
    'select jsonb_agg(to_jsonb(e))::text from public.events e where e.workspace_id = %L',
    'select jsonb_agg(to_jsonb(s))::text from public.sessions s where s.workspace_id = %L',
    'select public.session_roster_v1(%1$L, ''' || pg_temp.u(705) || ''')::text',
    'select public.export_my_data(%L)::text']) q
$f$;
-- the calendar a person subscribes to, with everything it can show
create function pg_temp.feed(n int) returns text language plpgsql as $f$
declare v_token text;
begin
  v_token := pg_temp.run_as(n, 'select public.me_calendar_feed_rotate_v1(null, null) ->> ''token''');
  perform pg_temp.run_as(n, 'select public.me_calendar_feed_set_v1(''full'')::text');
  return public.me_calendar_feed_read_v1(v_token)::text;
end $f$;
select ok(pg_temp.reads(2) || pg_temp.reads(3) || pg_temp.reads(5) !~ 'ERR ', 'each of these reads answers a colleague and the planner');
select ok(pg_temp.feed(2) like '%Yoga%' and pg_temp.feed(2) || pg_temp.feed(3) || pg_temp.feed(4) !~* '(sick|leave)', 'no calendar feed says why');
select ok(pg_temp.reads(3) !~* '"(sick|leave)"', 'a colleague finds no kind in what they read');
select ok(pg_temp.reads(4) !~* '"(sick|leave)"', 'a customer finds none');
select ok(pg_temp.reads(5) !~* '"(sick|leave)"' and pg_temp.reads(5) like '%' || pg_temp.got('flu', 'absence_id') || '%', 'the planner finds the time away and no kind');
select ok(pg_temp.reads(1, '{"client_id": "assistant"}') !~* '"(sick|leave)"' and pg_temp.reads(1, '{"client_id": "assistant"}') not like '%' || pg_temp.got('flu', 'absence_id') || '%', 'an assistant of the owner finds neither');
select is(pg_temp.run_as(3, format('select jsonb_array_length(public.absences_v1(%L, current_setting(''t.today'')::date, current_setting(''t.today'')::date + 40))::text', pg_temp.u(101))), '0', 'a colleague reads no absence of hers');
select ok(pg_temp.run_as(2, format('select public.export_my_data(%L)::text', pg_temp.u(101))) ~ '"sick"', 'her own export carries it');

select pg_temp.ask('gone', 2, 990, 'leave', pg_temp.d('monday') + 28, pg_temp.d('monday') + 29);

-- ── turned off ──────────────────────────────────────────────────────────────────────────────────────────────────────
do $$ begin
  update public.workspaces set feature_flags = feature_flags || '{"sessions": false}' where id = pg_temp.u(101);
end $$;
select is(pg_temp.each(pg_temp.touched(2, 'flu'), 'role'), 'none', 'without the sessions an absence stands and touches nothing');
do $$ begin
  update public.workspaces set feature_flags = feature_flags || '{"sessions": true, "memberAbsences": false}' where id = pg_temp.u(101);
end $$;
select ok(pg_temp.open(pg_temp.d('monday'), '10:00', '11:00'), 'without the feature nobody is away');

-- ── a membership erased, also where the feature is off ──────────────────────────────────────────────────────────────
select is(pg_temp.run_as(2, format('select x ->> ''count'' from jsonb_array_elements(public.preview_my_erasure(%L) -> ''removed'') x where x ->> ''store'' = ''absences''', pg_temp.u(101))),
          (select count(*)::text from public.member_absences a where a.member_id = pg_temp.u(202)), 'the preview counts her absences among what goes');
select is(pg_temp.state('gone') || pg_temp.run_as(2, format('select public.erase_my_membership(%L)::text', pg_temp.u(101))), 'requested', 'she erases her membership while a request waits');
select is((select e.status from public.events e where e.id = pg_temp.got('gone', 'event_id')::uuid) || (select count(*) from public.member_absences a where a.member_id = pg_temp.u(202))
          || (select count(*) from public.command_request r where r.command like 'absence%' and r.outcome ->> 'member_id' = pg_temp.u(202)::text), 'withdrawn00',
          'the request is withdrawn, and no absence and no answer about one is left');
select is(pg_temp.state('rosa'), 'in_force', 'the absence of somebody else stays');

select * from finish();
rollback;
