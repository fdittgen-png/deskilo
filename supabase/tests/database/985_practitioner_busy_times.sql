-- SPDX-License-Identifier: AGPL-3.0-or-later
-- "My busy times": what a person who works for several businesses of this installation lets one of them know.
--   * Off unless the person chose the business; the two wider audiences are refused by every function that writes a choice.
--   * practitioner_busy_times answers a start and an end, merged, for a day by the clock of the business that asks.
--   * session_practitioner_away takes the time out of the offered times and refuses a date moved to it, in the words of an
--     absence; what lists the classes of an absence stays with the absence.
--   * A way between two places that is too short is said to the planner, who goes on with a reason. Rolled back.
begin;
select plan(94);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00051710' || lpad(n::text, 4, '0'))::uuid;
$$;
-- as person n: the statement's text, or the refusal with every word of it
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text; h text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail, h = pg_exception_hint;
    v := concat_ws('|', 'ERR ' || sqlstate, coalesce(d, ''), coalesce(h, ''), sqlerrm);
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
-- the state and the detail alone
create function pg_temp.short(p_answer text) returns text language sql immutable as $f$
  select case when p_answer like 'ERR%' then concat_ws(' ', split_part(p_answer, '|', 1), nullif(split_part(p_answer, '|', 2), '')) else p_answer end
$f$;
create function pg_temp.d(p_key text) returns date language sql as $f$ select current_setting('t.' || p_key)::date $f$;
-- a wall time in Paris
create function pg_temp.at(p_day date, p_time time) returns timestamptz language sql as $f$
  select (p_day + p_time) at time zone 'Europe/Paris'
$f$;
-- Dalia's choice for the part, by network reference, as the app of today writes it
create function pg_temp.choose(p_audience text, p_spaces int[] default '{}') returns text language plpgsql as $f$
declare v_before jsonb := public.account_visibility_saved_field(pg_temp.u(2), 'busy_times'); v_refs text[];
begin
  select coalesce(array_agg(w.network_id), '{}') into v_refs from public.workspaces w where w.id in (select pg_temp.u(x) from unnest(p_spaces) x);
  return pg_temp.run_as(2, format('select (public.set_visibility_if_unchanged_network_v1(%L, %L, %L::text[], %L::jsonb) ->> ''schema_version'')',
    'busy_times', p_audience, v_refs, v_before));
end $f$;
-- the busy times of a practitioner as wall times of Paris
create function pg_temp.busy(p_space int, p_who int, p_day date) returns text language sql as $f$
  select coalesce(string_agg(to_char(b.starts_at at time zone 'Europe/Paris', 'DD HH24:MI') || '-'
                             || to_char(b.ends_at at time zone 'Europe/Paris', 'DD HH24:MI'), ',' order by b.starts_at), 'none')
    from public.practitioner_busy_times(pg_temp.u(p_space), pg_temp.u(p_who), p_day) b
$f$;
create function pg_temp.dd(p_day date, p_from text, p_to text, p_next int default 0) returns text language sql as $f$
  select to_char(p_day, 'DD ') || p_from || '-' || to_char(p_day + p_next, 'DD ') || p_to
$f$;
create function pg_temp.works(p_day date, p_from time, p_to time) returns boolean language sql as $f$
  select public.session_practitioner_works(pg_temp.u(101), pg_temp.u(501), pg_temp.at(p_day, p_from), pg_temp.at(p_day, p_to))
$f$;
-- one date of Studio A's weekly class changed
create function pg_temp.change(p_day date, p_change jsonb) returns text language sql as $f$
  select pg_temp.run_as(1, format('select (public.session_exception_save(%L, %L, %s, %L, %L) ->> ''revision'' is not null)::text',
    pg_temp.u(101), e.id, e.revision, p_day, p_change))
    from public.session_timetable_entries e where e.workspace_id = pg_temp.u(101)
$f$;
create function pg_temp.moved(p_day date, p_time time, p_more jsonb default '{}') returns jsonb language sql as $f$
  select jsonb_build_object('kind', 'moved', 'moved_to_date', p_day, 'moved_to_time', p_time) || p_more
$f$;
-- the same change laid down as a draft (the proposal), then published (its confirmation)
create function pg_temp.draft(p_key text, p_day date, p_change jsonb) returns void language sql as $f$
  select set_config('t.' || p_key, pg_temp.run_as(1, format('select public.session_change_set_save(%L, null, null, ''Week'', %L)::text', pg_temp.u(101),
    jsonb_build_array(jsonb_build_object('kind', 'exception', 'entry_id', e.id, 'expected_revision', e.revision, 'recurrence_date', p_day, 'change', p_change)))), true)
    from public.session_timetable_entries e where e.workspace_id = pg_temp.u(101)
$f$;
create function pg_temp.publish(p_key text) returns text language sql as $f$
  select pg_temp.run_as(1, format('select (public.session_change_set_publish(%L, %L, 1, gen_random_uuid()) ->> ''revision'')', pg_temp.u(101),
    current_setting('t.' || p_key)::jsonb ->> 'set_id'))
$f$;
create function pg_temp.offered(p_day date) returns text language sql as $f$
  select pg_temp.run_as(4, format($q$select coalesce(string_agg(to_char(f.starts_at at time zone 'Europe/Paris', 'HH24:MI'), ',' order by f.starts_at), 'none')
    from public.session_free_times_v1(%L, %L, %L, %L) f$q$, pg_temp.u(101), pg_temp.u(302), pg_temp.u(501), p_day))
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 owns every studio; 2 Dalia; 3 Eva; 4 Ada, a customer of Studio A
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'busy5171-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 4) n;
-- 101 Studio A asks; 102 Studio B and 104 Studio D are elsewhere; 103 is on the test side; 105 lies in London
insert into public.workspaces (id, name, country_code, currency_code, timezone, environment, created_by, feature_flags, role_permissions, booking_rules)
select pg_temp.u(s.id), s.name, 'FR', 'EUR', s.zone, s.side, pg_temp.u(1),
       '{"services": true, "sessions": true, "memberAbsences": true, "sessionAppointments": true}',
       '{"member": ["makeReservations", "viewRoster"]}', '{"open_weekdays": [1, 2, 3, 4, 5, 6, 7]}'
  from (values (101, 'Studio A', 'Europe/Paris', 'prod'), (102, 'Secret Studio B', 'Europe/Paris', 'prod'), (103, 'Test Studio', 'Europe/Paris', 'dev'),
               (104, 'Studio D', 'Europe/Paris', 'prod'), (105, 'London Studio', 'Europe/London', 'prod')) s(id, name, zone, side);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(w * 10 + n), pg_temp.u(w), pg_temp.u(n), n = 1, n = 1, 'active', '2026-01-01'
  from generate_series(101, 105) w, generate_series(1, 3) n;
insert into public.members (id, workspace_id, user_id, status, joined_at) values (pg_temp.u(1014), pg_temp.u(101), pg_temp.u(4), 'active', '2026-01-01');
-- Booked up to 60 days ahead: the days below lie 8 to 17 days off, by the weekday this runs on, and the usual window is shorter.
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery, session_step_minutes, session_opens_days)
select pg_temp.u(s.id), pg_temp.u(s.w), 'Secret ' || s.id, 0, 60, s.kind, case s.kind when 'class' then 12 else 1 end, 'online', 60, 60
  from (values (301, 101, 'class'), (302, 101, 'appointment'), (303, 102, 'class'), (304, 102, 'appointment'), (305, 103, 'class'),
               (306, 104, 'class'), (307, 105, 'class')) s(id, w, kind);
-- 501 to 505 Dalia in each studio, 511 and 512 Eva, 520 a practitioner without an account
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values
  (pg_temp.u(501), pg_temp.u(101), 'Dalia', pg_temp.u(1012)), (pg_temp.u(502), pg_temp.u(102), 'Dalia', pg_temp.u(1022)),
  (pg_temp.u(503), pg_temp.u(103), 'Dalia', pg_temp.u(1032)), (pg_temp.u(504), pg_temp.u(104), 'Dalia', pg_temp.u(1042)),
  (pg_temp.u(505), pg_temp.u(105), 'Dalia', pg_temp.u(1052)), (pg_temp.u(511), pg_temp.u(101), 'Eva', pg_temp.u(1013)),
  (pg_temp.u(512), pg_temp.u(102), 'Eva', pg_temp.u(1023)), (pg_temp.u(520), pg_temp.u(101), 'Guest', null);
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
select v.workspace_id, p.id, v.id from public.services v join public.session_practitioners p on p.workspace_id = v.workspace_id
 where v.workspace_id in (select pg_temp.u(w) from generate_series(101, 105) w);
insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, starts, ends, available)
select pg_temp.u(101), pg_temp.u(501), d, '08:00', '19:00', true from generate_series(1, 7) d;
-- the Monday after next, and the next Sunday on which the clocks change, a month ahead at least
do $setup$
declare v_monday date := (date_trunc('week', now() at time zone 'Europe/Paris')::date) + 14; v_change date;
begin
  perform set_config('t.monday', v_monday::text, true);
  select d into v_change from generate_series(v_monday + 6, v_monday + 400, interval '7 days') g(x), lateral (select x::date as d) y
   where pg_temp.at(d + 1, '00:00') - pg_temp.at(d, '00:00') <> interval '24 hours' order by d limit 1;
  perform set_config('t.change', v_change::text, true);
end $setup$;
insert into public.session_course_series (id, workspace_id, service_id, title, occurrences) values (pg_temp.u(601), pg_temp.u(102), pg_temp.u(303), 'Secret course', 6);
-- At Studio B on the Monday: a class at 9, a course date right after it, an appointment at 12, Eva's class at 14 with Dalia as second
-- teacher, a class called off at 16, a draft at 17, one that ends after midnight
insert into public.sessions (id, workspace_id, service_id, practitioner_id, course_series_id, starts_at, ends_at, capacity, origin, state)
select pg_temp.u(s.id), pg_temp.u(s.w), pg_temp.u(s.service), pg_temp.u(s.who), pg_temp.u(s.course), s.at, s.at + s.long, 1, s.origin, s.state
  from (values
    (701, 102, 303, 502, null::int, pg_temp.at(pg_temp.d('monday'), '09:00'), interval '1 hour', 'single', 'scheduled'),
    (702, 102, 303, 502, 601, pg_temp.at(pg_temp.d('monday'), '10:00'), '1 hour', 'single', 'scheduled'),
    (703, 102, 304, 502, null, pg_temp.at(pg_temp.d('monday'), '12:00'), '1 hour', 'appointment', 'scheduled'),
    (704, 102, 303, 512, null, pg_temp.at(pg_temp.d('monday'), '14:00'), '1 hour', 'single', 'scheduled'),
    (705, 102, 303, 502, null, pg_temp.at(pg_temp.d('monday'), '16:00'), '1 hour', 'single', 'cancelled'),
    (706, 102, 303, 502, null, pg_temp.at(pg_temp.d('monday'), '17:00'), '1 hour', 'single', 'draft'),
    (707, 102, 303, 502, null, pg_temp.at(pg_temp.d('monday'), '23:30'), '1 hour', 'single', 'scheduled'),
    -- the test side, Studio A itself, and the days after
    (711, 103, 305, 503, null, pg_temp.at(pg_temp.d('monday'), '18:00'), '1 hour', 'single', 'scheduled'),
    (712, 101, 301, 501, null, pg_temp.at(pg_temp.d('monday'), '08:00'), '1 hour', 'single', 'scheduled'),
    (713, 104, 306, 504, null, pg_temp.at(pg_temp.d('monday') + 1, '09:00'), '1 hour', 'single', 'scheduled'),
    (714, 102, 303, 502, null, pg_temp.at(pg_temp.d('monday') + 1, '09:30'), '1 hour', 'single', 'scheduled'),
    -- the day the clocks change, at its two ends, and the hour before and after it
    (721, 102, 303, 502, null, pg_temp.at(pg_temp.d('change'), '00:00') - interval '1 hour', '2 hours', 'single', 'scheduled'),
    (722, 102, 303, 502, null, pg_temp.at(pg_temp.d('change') + 1, '00:00') - interval '1 hour', '2 hours', 'single', 'scheduled'))
    s(id, w, service, who, course, at, long, origin, state);
do $$ begin
  perform public.session_leaders_write(pg_temp.u(704), jsonb_build_array(
    jsonb_build_object('practitioner_id', pg_temp.u(512), 'role', 'teacher'), jsonb_build_object('practitioner_id', pg_temp.u(502), 'role', 'teacher')));
  -- away at Studio B on the Wednesday, and no class: an absence there is no time taken there
  insert into public.member_absences (workspace_id, member_id, kind, starts_at, ends_at, first_day, last_day, state)
  values (pg_temp.u(102), pg_temp.u(1022), 'leave', pg_temp.at(pg_temp.d('monday') + 2, '00:00'), pg_temp.at(pg_temp.d('monday') + 3, '00:00'),
          pg_temp.d('monday') + 2, pg_temp.d('monday') + 2, 'approved');
end $$;

-- ── the part of "Who sees me" ──────────────────────────────────────────────────────────────────────────────────────
select is(public.account_audience_of(pg_temp.u(2), 'busy_times'), 'nobody', 'nobody reads it unless the person says so');
select is(pg_temp.busy(101, 501, pg_temp.d('monday')), 'none', 'and no business is answered');
select is(pg_temp.run_as(2, 'select public.my_visibility_network_v1() -> ''fields'' -> ''busy_times'' ->> ''audience'''), 'nobody', 'the page reads the part');
select is(pg_temp.run_as(2, 'select public.my_visibility() -> ''fields'' -> ''busy_times'' ->> ''audience'''), 'nobody', 'and so does the read before it');
select is(pg_temp.short(pg_temp.choose('my_spaces')), 'ERR DKG11 {"field": "audience", "reason": "not_offered"}', 'never every space at once');
select is(pg_temp.short(pg_temp.choose('signed_in')), 'ERR DKG11 {"field": "audience", "reason": "not_offered"}', 'never anybody signed in');
select is(pg_temp.short(pg_temp.run_as(2, 'select public.set_visibility(''busy_times'', ''my_spaces'')::text')), 'ERR DKG11 {"field": "audience", "reason": "not_offered"}', 'nor through the earlier command');
select is(pg_temp.short(pg_temp.run_as(2, 'select public.set_visibility(''busy_times'', ''signed_in'')::text')), 'ERR DKG11 {"field": "audience", "reason": "not_offered"}', 'neither of the two');
select throws_ok($$insert into public.account_field_audience (user_id, field, audience) values (pg_temp.u(2), 'busy_times', 'my_spaces')$$, '23514', null, 'the table refuses it too');
select is(pg_temp.run_as(2, format('select public.set_visibility(''busy_times'', ''chosen_spaces'', array[%L::uuid])::text', pg_temp.u(101))), '', 'the earlier command opens it to one space');
select is(public.account_audience_of(pg_temp.u(2), 'busy_times'), 'chosen_spaces', 'and it is kept');
select is(pg_temp.choose('nobody'), '1', 'and taken back');
select is(pg_temp.choose('chosen_spaces', array[101]), '1', 'Dalia opens it to Studio A');
select ok(pg_temp.run_as(3, format('select public.visible_account(%L)::text', pg_temp.u(2))) ~ '^\{(?!.*busy_times)', 'it is no part of the profile others read');
select ok(pg_temp.run_as(2, 'select public.preview_my_account(''my_spaces'')::text') ~ '^\{(?!.*busy_times)', 'nor of how others see her');
select is(pg_temp.run_as(2, format($q$select string_agg(b ->> 'workspace_id', ',') from jsonb_array_elements(public.my_business_capacities_v1() -> 'businesses') b
                                       where b -> 'parts' ? 'busy_times'$q$)), pg_temp.u(101)::text, 'her own list names it at Studio A alone');

-- ── the times ──────────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.busy(101, 501, pg_temp.d('monday')),
          concat_ws(',', pg_temp.dd(pg_temp.d('monday'), '09:00', '11:00'), pg_temp.dd(pg_temp.d('monday'), '12:00', '13:00'),
                    pg_temp.dd(pg_temp.d('monday'), '14:00', '15:00'), pg_temp.dd(pg_temp.d('monday'), '23:30', '00:00', 1)),
          'a class with the course date after it as one, an appointment, a class she helps to teach; nothing called off, drafted, on the test side or of Studio A');
select is(pg_temp.busy(101, 501, pg_temp.d('monday') + 1),
          concat_ws(',', pg_temp.dd(pg_temp.d('monday') + 1, '00:00', '00:30'), pg_temp.dd(pg_temp.d('monday') + 1, '09:00', '10:30')),
          'the rest after midnight, and two studios at once as one time');
select is(pg_temp.busy(101, 501, pg_temp.d('monday') + 2), 'none', 'an absence at another studio is not taken');
select is((select string_agg(k, ',' order by k) from (select distinct jsonb_object_keys(to_jsonb(b)) as k
            from public.practitioner_busy_times(pg_temp.u(101), pg_temp.u(501), pg_temp.d('monday')) b) x), 'ends_at,starts_at', 'a start and an end, and no other field');
select is(pg_temp.busy(102, 502, pg_temp.d('monday')), 'none', 'Studio B was not chosen and is told nothing');
select is(pg_temp.busy(101, 511, pg_temp.d('monday')), 'none', 'Eva chose nothing');
select is(pg_temp.busy(101, 520, pg_temp.d('monday')), 'none', 'a practitioner without an account has no times elsewhere');
select is(pg_temp.busy(102, 501, pg_temp.d('monday')), 'none', 'a practitioner of another business is not one of the asking business');
-- the day the clocks change begins and ends at its own midnights
select is((select string_agg(b.starts_at::text || b.ends_at::text, ',' order by b.starts_at) from public.practitioner_busy_times(pg_temp.u(101), pg_temp.u(501), pg_temp.d('change')) b),
          (pg_temp.at(pg_temp.d('change'), '00:00')::text || (pg_temp.at(pg_temp.d('change'), '00:00') + interval '1 hour')::text) || ','
          || ((pg_temp.at(pg_temp.d('change') + 1, '00:00') - interval '1 hour')::text || pg_temp.at(pg_temp.d('change') + 1, '00:00')::text),
          'the day the clocks change is cut at its own two ends');
-- London asks by its own clock
select is(pg_temp.choose('chosen_spaces', array[101, 105]), '1', 'London is chosen as well');
select is(pg_temp.busy(105, 505, pg_temp.d('monday')),
          concat_ws(',', pg_temp.dd(pg_temp.d('monday'), '08:00', '11:00'), pg_temp.dd(pg_temp.d('monday'), '12:00', '13:00'),
                    pg_temp.dd(pg_temp.d('monday'), '14:00', '15:00'), to_char(pg_temp.d('monday'), 'DD ') || '23:30-' || to_char(pg_temp.d('monday') + 1, 'DD ') || '00:30'),
          'an hour later in London the same class ends before midnight, and Studio A counts as elsewhere there');
-- the test side
select is(pg_temp.choose('chosen_spaces', array[103]), '1', 'only the business on the test side is chosen');
select is(pg_temp.busy(103, 503, pg_temp.d('monday')), 'none', 'no real time fills one on the test side');
select is(pg_temp.busy(101, 501, pg_temp.d('monday')), 'none', 'and Studio A is answered nothing at once');
select is(pg_temp.choose('chosen_spaces', array[101]), '1', 'Studio A again');
select isnt(pg_temp.busy(101, 501, pg_temp.d('monday')), 'none', 'and it is answered at once');
do $$ begin update public.workspaces set feature_flags = feature_flags || '{"sessions": false}' where id = pg_temp.u(104); end $$;
select is(pg_temp.busy(101, 501, pg_temp.d('monday') + 1),
          concat_ws(',', pg_temp.dd(pg_temp.d('monday') + 1, '00:00', '00:30'), pg_temp.dd(pg_temp.d('monday') + 1, '09:30', '10:30')),
          'a business that gives no classes any more takes no time');

-- ── who may ask ────────────────────────────────────────────────────────────────────────────────────────────────────
select ok(not has_function_privilege('authenticated', 'public.practitioner_busy_times(uuid, uuid, date)', 'execute'), 'no account calls it');
select ok(not has_function_privilege('anon', 'public.practitioner_busy_times(uuid, uuid, date)', 'execute'), 'nor anybody signed out');
select ok(not exists (select 1 from pg_proc p, unnest(array['anon', 'authenticated']) r where p.pronamespace = 'public'::regnamespace
                       and p.proname in ('session_practitioner_elsewhere', 'session_practitioner_absent', 'session_practitioner_opened_by', 'session_date_travel_short', 'session_practitioner_away')
                       and has_function_privilege(r, p.oid, 'execute')), 'nor what it is made of');
select is((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace
            and p.proname in ('session_practitioner_elsewhere', 'session_practitioner_absent', 'session_practitioner_opened_by', 'session_date_travel_short')), 4, 'and all four are there');

-- ── the times offered ──────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.works(pg_temp.d('monday'), '09:30', '10:30'), false, 'she does not work at Studio A then');
select is(pg_temp.works(pg_temp.d('monday'), '08:00', '09:00'), true, 'a class of Studio A itself is never elsewhere');
select is(pg_temp.works(pg_temp.d('monday'), '11:00', '12:00'), true, 'between two times taken she works');
select is(pg_temp.offered(pg_temp.d('monday')), '11:00,13:00,15:00,16:00,17:00,18:00', 'a customer is offered what is left, and not told why');
select is(pg_temp.short(pg_temp.run_as(4, format('select public.session_free_times_v1(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(302), pg_temp.u(501), pg_temp.d('monday') + 2))) like 'ERR%', false, 'another day answers as before');

-- ── one date of the timetable ──────────────────────────────────────────────────────────────────────────────────────
do $do$ begin perform set_config('t.weekly', pg_temp.run_as(1, format('select public.session_entry_save(%L, null, null, %L)::text', pg_temp.u(101), jsonb_build_object(
  'service_id', pg_temp.u(301), 'practitioner_id', pg_temp.u(501), 'weekday', 1, 'starts_local', '12:15', 'valid_from', pg_temp.d('monday')))), true); end $do$;
select ok(exists (select 1 from public.sessions s where s.workspace_id = pg_temp.u(101) and s.recurrence_date = pg_temp.d('monday') and s.state = 'scheduled'),
          'the weekly class is made, also over a time taken elsewhere');
select is(pg_temp.short(pg_temp.change(pg_temp.d('monday'), pg_temp.moved(pg_temp.d('monday') + 1, '09:45'))), 'ERR DKO02 practitioner_away', 'its date is not moved to such a time');
select is(pg_temp.change(pg_temp.d('monday'), pg_temp.moved(pg_temp.d('monday') + 1, '15:00', jsonb_build_object('practitioner_id', pg_temp.u(511)))), 'true', 'Eva gives it on the Tuesday');
select is(pg_temp.change(pg_temp.d('monday'), pg_temp.moved(pg_temp.d('monday') + 1, '09:45', jsonb_build_object('practitioner_id', pg_temp.u(511)))), 'true', 'she may at a quarter to ten');
do $do$ begin perform set_config('t.elsewhere', pg_temp.change(pg_temp.d('monday'), pg_temp.moved(pg_temp.d('monday') + 1, '09:45', jsonb_build_object('practitioner_id', pg_temp.u(501)))), true); end $do$;
select is(pg_temp.short(current_setting('t.elsewhere')), 'ERR DKO02 practitioner_away', 'Dalia is not put onto it');
select is(pg_temp.short(pg_temp.change(pg_temp.d('monday'), pg_temp.moved(pg_temp.d('monday') + 1, '09:45', jsonb_build_object('practitioner_id', pg_temp.u(511), 'leaders', jsonb_build_array(
  jsonb_build_object('practitioner_id', pg_temp.u(511), 'role', 'teacher'), jsonb_build_object('practitioner_id', pg_temp.u(501), 'role', 'teacher')))))),
  'ERR DKO02 practitioner_away', 'nor as the second teacher');
select ok(current_setting('t.elsewhere') !~* 'secret|studio|elsewhere|busy|0009|10:30|09:30', 'the refusal names no title, business or time');
-- an absence on the same day is refused in the same words
do $$ begin
  insert into public.member_absences (id, workspace_id, member_id, kind, starts_at, ends_at, first_day, last_day, state)
  values (pg_temp.u(801), pg_temp.u(101), pg_temp.u(1012), 'leave', pg_temp.at(pg_temp.d('monday') + 1, '00:00'), pg_temp.at(pg_temp.d('monday') + 2, '00:00'),
          pg_temp.d('monday') + 1, pg_temp.d('monday') + 1, 'approved');
end $$;
select is(pg_temp.choose('nobody'), '1', 'Dalia switches her times off');
select is(pg_temp.busy(101, 501, pg_temp.d('monday')) || pg_temp.busy(101, 501, pg_temp.d('monday') + 1), 'nonenone', 'and nothing is answered from then on');
select is(pg_temp.change(pg_temp.d('monday'), pg_temp.moved(pg_temp.d('monday') + 1, '09:45', jsonb_build_object('practitioner_id', pg_temp.u(501)))), current_setting('t.elsewhere'),
          'her absence at Studio A still refuses, word for word as the time taken elsewhere did');
select is(pg_temp.works(pg_temp.d('monday') + 1, '15:00', '16:00'), false, 'and takes her hours');
select is(pg_temp.works(pg_temp.d('monday'), '09:30', '10:30'), true, 'the time of the class elsewhere is open again');
-- what an absence touches: Eva is absent, Dalia is the other teacher and merely taken elsewhere
do $$ begin
  update public.member_absences set state = 'withdrawn' where id = pg_temp.u(801);
  insert into public.sessions (id, workspace_id, service_id, practitioner_id, starts_at, ends_at, capacity, origin, state)
  values (pg_temp.u(731), pg_temp.u(101), pg_temp.u(301), pg_temp.u(511), pg_temp.at(pg_temp.d('monday'), '14:15'), pg_temp.at(pg_temp.d('monday'), '14:45'), 12, 'single', 'scheduled');
  perform public.session_leaders_write(pg_temp.u(731), jsonb_build_array(
    jsonb_build_object('practitioner_id', pg_temp.u(511), 'role', 'teacher'), jsonb_build_object('practitioner_id', pg_temp.u(501), 'role', 'teacher')));
  insert into public.member_absences (id, workspace_id, member_id, kind, starts_at, ends_at, first_day, last_day, state)
  values (pg_temp.u(802), pg_temp.u(101), pg_temp.u(1013), 'leave', pg_temp.at(pg_temp.d('monday'), '00:00'), pg_temp.at(pg_temp.d('monday') + 1, '00:00'),
          pg_temp.d('monday'), pg_temp.d('monday'), 'approved');
end $$;
select is(pg_temp.choose('chosen_spaces', array[101]), '1', 'on again');
select is(pg_temp.run_as(1, format($q$select x ->> 'other_teacher' from jsonb_array_elements(public.absence_sessions_v1(%L, %L) -> 'sessions') x where x ->> 'session_id' = %L$q$,
                                    pg_temp.u(101), pg_temp.u(802), pg_temp.u(731))), 'true', 'what follows from an absence does not count time taken elsewhere');

-- ── switched between a proposal and its confirmation ───────────────────────────────────────────────────────────────
do $$ begin perform pg_temp.draft('first', pg_temp.d('monday') + 7, pg_temp.moved(pg_temp.d('monday') + 1, '09:45')); end $$;
select is(pg_temp.short(pg_temp.publish('first')), 'ERR DKO02 practitioner_away', 'a proposal onto a time taken elsewhere is refused');
select is(pg_temp.choose('nobody'), '1', 'switched off after the proposal');
select is(pg_temp.publish('first'), '2', 'the confirmation reads again and goes through');
do $$ begin perform pg_temp.draft('second', pg_temp.d('monday') + 14, pg_temp.moved(pg_temp.d('monday'), '09:45')); end $$;
select is(pg_temp.choose('chosen_spaces', array[101]), '1', 'switched on after the proposal');
select is(pg_temp.short(pg_temp.publish('second')), 'ERR DKO02 practitioner_away', 'the confirmation is refused');
select is(split_part(pg_temp.publish('second'), '|', 3), 'item:1 ' || pg_temp.d('monday')::text, 'it names the change and the day it was moved to, as for an absence');

-- ── the way between two places ─────────────────────────────────────────────────────────────────────────────────────
-- the minutes as person n reads them
create function pg_temp.minutes(n int) returns text language sql as $f$
  select pg_temp.run_as(n, format('select string_agg(minutes::text, '','') from public.session_practitioner_travel where practitioner_id = %L', pg_temp.u(501)))
$f$;
create function pg_temp.revision() returns int language sql as $f$ select revision from public.session_practitioners where id = pg_temp.u(501) $f$;
select is(pg_temp.minutes(1), 'null', 'no minutes are needed unless said: there is no row');
select is(pg_temp.change(pg_temp.d('monday') + 21, pg_temp.moved(pg_temp.d('monday'), '11:00')), 'true', 'without them a class may begin as another ends');
create function pg_temp.save(p_more text) returns text language sql as $f$
  select pg_temp.run_as(1, format('select (public.session_practitioner_save_v1(%L, %L, ''Dalia'', '''', array[%L, %L]::uuid[], %L::jsonb%s) is not null)::text', pg_temp.u(101), pg_temp.u(501),
    pg_temp.u(301), pg_temp.u(302), (select jsonb_agg(jsonb_build_object('weekday', d, 'starts', '08:00', 'ends', '19:00')) from generate_series(1, 7) d), p_more))
$f$;
do $$ begin perform set_config('t.revision', pg_temp.revision()::text, true); end $$;
select is(pg_temp.save(format(', p_travel_minutes => 45, p_expected_revision => %s', current_setting('t.revision'))), 'true', 'the planner says 45 minutes');
select ok(pg_temp.revision() > current_setting('t.revision')::int, 'a change of the minutes alone moves the practitioner''s revision on');
select is(pg_temp.short(pg_temp.save(format(', p_travel_minutes => 30, p_expected_revision => %s', current_setting('t.revision')))), 'ERR DKO05 practitioner_changed',
          'and one written over an older reading is refused');
select is(pg_temp.save(''), 'true', 'an app that does not know the setting saves the practitioner');
select is(pg_temp.minutes(1), '45', 'and leaves it as it was, for whoever manages the services to read');
select is(pg_temp.minutes(2), 'null', 'a member without that right reads no row');
select is(pg_temp.run_as(2, format('with w as (update public.session_practitioner_travel set minutes = 5 where practitioner_id = %L returning 1) select count(*)::text from w', pg_temp.u(501))), '0',
          'and changes none');
select is(pg_temp.short(pg_temp.run_as(2, format('insert into public.session_practitioner_travel (practitioner_id, workspace_id, minutes) values (%L, %L, 5) returning 1', pg_temp.u(503), pg_temp.u(101)))), 'ERR 42501',
          'and adds none');
-- the export of the business, as a person who may export: with the table only where they may read it
do $$ begin update public.workspaces set role_permissions = '{"member": ["makeReservations", "viewRoster", "exportData"]}' where id = pg_temp.u(101); end $$;
create function pg_temp.exports(n int) returns text language sql as $f$
  select pg_temp.run_as(n, format('select count(*) || '' '' || count(*) filter (where e ->> ''table'' = ''session_practitioner_travel'') from jsonb_array_elements(public.export_workspace_records(%L)) e', pg_temp.u(101)))
$f$;
select matches(pg_temp.exports(1), '^[1-9][0-9]* 1$', 'the export carries the table for whoever manages the services');
select matches(pg_temp.exports(2), '^[1-9][0-9]* 0$', 'and leaves it out for who may export and does not manage them');
do $$ begin update public.workspaces set role_permissions = '{"member": ["makeReservations", "viewRoster"]}' where id = pg_temp.u(101); end $$;
select is(pg_temp.save(', p_travel_minutes => 0'), 'true', 'no minutes any more');
select is((select count(*)::int from public.session_practitioner_travel), 0, 'leaves no row');
select is(pg_temp.short(pg_temp.save(', p_travel_minutes => -1')) like 'ERR 23514%', true, 'less than none is refused');
select is(pg_temp.short(pg_temp.save(', p_travel_minutes => 241')) like 'ERR 23514%', true, 'more than 240 are refused');
select is(pg_temp.save(', p_travel_minutes => 240'), 'true', '240 are not');
select is(pg_temp.save(', p_travel_minutes => 45'), 'true', '45 again');
-- a class at Studio B from 8 to 9 on the Thursday
do $$ begin
  insert into public.sessions (id, workspace_id, service_id, practitioner_id, starts_at, ends_at, capacity, origin, state)
  values (pg_temp.u(741), pg_temp.u(102), pg_temp.u(303), pg_temp.u(502), pg_temp.at(pg_temp.d('monday') + 3, '08:00'), pg_temp.at(pg_temp.d('monday') + 3, '09:00'), 12, 'single', 'scheduled');
end $$;
do $do$ begin perform set_config('t.short', pg_temp.change(pg_temp.d('monday') + 28, pg_temp.moved(pg_temp.d('monday') + 3, '09:15')), true); end $do$;
select is(current_setting('t.short'), 'ERR DKO02|travel_short|' || (pg_temp.d('monday') + 3)::text || '|the time to get there is short',
          'end at nine, start at a quarter past: the planner is told that the time to get there is short, and no more');
select is(pg_temp.short(pg_temp.change(pg_temp.d('monday') + 28, pg_temp.moved(pg_temp.d('monday') + 3, '07:00'))), 'ERR DKO02 travel_short', 'the same before a time taken');
select ok(pg_temp.offered(pg_temp.d('monday') + 3) like '09:00,%', 'and a customer is offered the hour right after');
select is(pg_temp.change(pg_temp.d('monday') + 28, pg_temp.moved(pg_temp.d('monday') + 3, '09:45')), 'true', 'exactly 45 minutes are enough');
select is(pg_temp.short(pg_temp.change(pg_temp.d('monday') + 28, pg_temp.moved(pg_temp.d('monday') + 3, '09:15', '{"travel_reason": "  "}'))), 'ERR DKO02 travel_short', 'a blank is no reason');
select is(pg_temp.short(pg_temp.change(pg_temp.d('monday') + 28, pg_temp.moved(pg_temp.d('monday') + 3, '08:30', '{"travel_reason": "She said so"}'))), 'ERR DKO02 practitioner_away', 'a reason is none for a time that is taken');
select is(pg_temp.works(pg_temp.d('monday') + 3, '09:00', '10:00'), true, 'the minutes hide no time');
do $$ begin perform pg_temp.draft('third', pg_temp.d('monday') + 28, pg_temp.moved(pg_temp.d('monday') + 3, '09:15', '{"travel_reason": "Dalia comes by bicycle"}')); end $$;
select is(pg_temp.publish('third'), '2', 'with a reason the planner goes on');
select is((select items -> 0 -> 'change' ->> 'travel_reason' from public.session_change_sets where id = (current_setting('t.third')::jsonb ->> 'set_id')::uuid), 'Dalia comes by bicycle', 'and the reason stays with the change');
select is(pg_temp.short(pg_temp.change(pg_temp.d('monday') + 28, null)), 'true', 'the date goes back to its weekly place without a question');

-- ── who no longer is a practitioner with an account here ───────────────────────────────────────────────────────────
-- years of classes elsewhere, then the plan of the read itself
do $$ begin
  insert into public.sessions (workspace_id, service_id, practitioner_id, starts_at, ends_at, capacity, origin, state)
  select pg_temp.u(102), pg_temp.u(303), pg_temp.u(who), pg_temp.at(pg_temp.d('monday') - 30 - n, '12:00') + make_interval(hours => who - 502), pg_temp.at(pg_temp.d('monday') - 30 - n, '12:30') + make_interval(hours => who - 502), 12, 'single', 'completed'
    from generate_series(1, 500) n, unnest(array[502, 512]) who;
end $$;
analyze public.sessions;
analyze public.session_leaders;
create function pg_temp.plan() returns setof text language plpgsql as $f$
declare v_src text;
begin
  select replace(replace(replace(p.prosrc, 'p_workspace_id', '$1'), 'p_practitioner_id', '$2'), 'p_span', '$3') into v_src
    from pg_proc p where p.oid = 'public.session_practitioner_elsewhere(uuid, uuid, tstzrange)'::regprocedure;
  execute 'prepare elsewhere(uuid, uuid, tstzrange) as ' || v_src;
  return query execute format('explain (analyze, costs off) execute elsewhere(%L, %L, %L)', pg_temp.u(101), pg_temp.u(501),
    tstzrange(pg_temp.at(pg_temp.d('monday'), '08:00'), pg_temp.at(pg_temp.d('monday'), '19:00'), '[)'));
end $f$;
do $do$ begin perform set_config('t.index', (select string_agg(x, ' ') from pg_temp.plan() x), true); end $do$;
select ok(current_setting('t.index') like '%sessions_practitioner_free%', 'the classes elsewhere are read by the index that keeps a practitioner from two at once');
do $$ begin update public.session_practitioners set retired_at = now() where id = pg_temp.u(501); end $$;
select is(pg_temp.busy(101, 501, pg_temp.d('monday')), 'none', 'a retired practitioner is answered nothing');
do $$ begin update public.session_practitioners set retired_at = null where id = pg_temp.u(501); end $$;
select isnt(pg_temp.busy(101, 501, pg_temp.d('monday')), 'none', 'one who comes back is');
do $$ begin update public.members set status = 'exited' where id = pg_temp.u(1012); end $$;
select is(pg_temp.busy(101, 501, pg_temp.d('monday')), 'none', 'an account that left Studio A tells it nothing');

select * from finish();
rollback;
