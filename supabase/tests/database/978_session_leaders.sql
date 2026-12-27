-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A class can be led by several people, teachers and organisers. Every session and every timetable entry keeps its leaders in
-- order, the lead first; the timetable carries them to the dates it makes, one date may have its own leaders and its own
-- places. Nobody is taken twice, whatever they do in the class; each teacher earns under their own engagement; an organiser
-- reads the roster and never a protected record. Rolled back.
-- The race of two connections is scripts/session_leaders_race.sh.
begin;
select plan(88);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00009780' || lpad(n::text, 4, '0'))::uuid;
$$;
-- [p_sql] as person [n]: its answer, or the refusal's code with its detail
create function pg_temp.run_as(n int, p_sql text, p_claims jsonb default '{}') returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2') || p_claims)::text, true);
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
-- the same as the server
create function pg_temp.server(p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  execute p_sql into v;
  return coalesce(v, 'ok');
exception when others then
  get stacked diagnostics d = pg_exception_detail;
  return 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
end $f$;
-- the field [k] of an answer, or the refusal's code and reason
create function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb #>> string_to_array(k, '.')
              when p like 'ERR % {%' then split_part(p, ' ', 2) || coalesce(' ' || (substr(p, position('{' in p))::jsonb ->> 'reason'), '')
              else p end
$f$;
-- a list of leaders: 't401' is a teacher, 'o403' an organiser
create function pg_temp.l(variadic p text[]) returns jsonb language sql immutable as $f$
  select jsonb_agg(jsonb_build_object('practitioner_id', pg_temp.u(substr(x, 2)::int),
           'role', case left(x, 1) when 't' then 'teacher' else 'organiser' end) order by o)
    from unnest(p) with ordinality y(x, o)
$f$;
-- who leads a session, and an entry, in their order
create function pg_temp.led(p uuid) returns text language sql as $f$
  select string_agg(left(l.role, 1) || right(l.practitioner_id::text, 3) || '@' || l.position, ' ' order by l.position)
    from public.session_leaders l where l.session_id = p
$f$;
create function pg_temp.entry_led(p uuid) returns text language sql as $f$
  select string_agg(left(l.role, 1) || right(l.practitioner_id::text, 3) || '@' || l.position, ' ' order by l.position)
    from public.session_entry_leaders l where l.entry_id = p
$f$;
-- the first date of the timetable here, a week ahead, and the session an entry makes [n] weeks later
create function pg_temp.d(n int default 0) returns date language sql as $f$
  select public.workspace_today(pg_temp.u(101)) + 7 + 7 * n
$f$;
create function pg_temp.at_date(p_entry uuid, n int default 0) returns uuid language sql as $f$
  select s.id from public.sessions s where s.entry_id = p_entry and s.recurrence_date = pg_temp.d(n)
$f$;
-- the owner saves an entry at [p_at] with [p_more] over the usual one
create function pg_temp.save(p_at text, p_more jsonb, p_entry uuid default null, p_booked text default 'keep') returns text language sql as $f$
  select pg_temp.run_as(1, format('select public.session_entry_save(%L, %L, %L, %L, %L)::text', pg_temp.u(101), p_entry,
    (select e.revision from public.session_timetable_entries e where e.id = p_entry),
    jsonb_build_object('service_id', pg_temp.u(301), 'weekday', extract(isodow from pg_temp.d()), 'starts_local', p_at,
      'valid_from', pg_temp.d(), 'capacity', 4) || p_more, p_booked))
$f$;
create function pg_temp.except_date(p_entry uuid, n int, p_change jsonb, p_booked text default 'keep') returns text language sql as $f$
  select pg_temp.run_as(1, format('select public.session_exception_save(%L, %L, %L, %L, %L, %L)::text', pg_temp.u(101), p_entry,
    (select e.revision from public.session_timetable_entries e where e.id = p_entry), pg_temp.d(n), p_change, p_booked))
$f$;
create function pg_temp.book(p_session uuid, p_member int) returns text language sql as $f$
  select pg_temp.f(pg_temp.run_as(1, format('select public.session_book_for_client_v1(%L, %L, %L, %L)::text', pg_temp.u(101),
    gen_random_uuid(), p_session, pg_temp.u(p_member))), 'state')
$f$;
create temp table kept (k text primary key, v uuid) on commit drop;
grant select on kept to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'lead978-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 30) n;
-- 1 the owner; 2 Ben and 5 Anna teach, 3 Olga organises; 4 owns another business; 6 a member; 7 no member; 11 to 30 customers
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, role_permissions, feature_flags) values
  (pg_temp.u(101), 'Studio 978', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"admin": ["managePurchases", "viewFinances"], "member": ["viewRoster", "checkInSessions", "readClientRecords"]}',
   '{"services": true, "sessions": true, "sessionNotices": true, "sessionPasses": true, "invoiceCreditNotes": true, "standaloneInvoicing": true, "clientRecords": true, "moneyTab": true, "purchases": true, "sessionFreelanceFees": true}'),
  (pg_temp.u(102), 'Elsewhere 978', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(4), '{}', '{"services": true, "sessions": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(case when n = 4 then 102 else 101 end), pg_temp.u(n), n in (1, 4), n in (1, 4), 'active', '2026-01-01'
  from generate_series(1, 30) n where n <> 7;
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Workshop', 0, 60, 'class', 4, 'online'),
  (pg_temp.u(302), pg_temp.u(101), 'Massage', 0, 60, 'appointment', 1, 'online'),
  (pg_temp.u(303), pg_temp.u(102), 'Elsewhere', 0, 60, 'class', 4, 'online');
insert into public.session_practitioners (id, workspace_id, display_name, member_id, retired_at) values
  (pg_temp.u(401), pg_temp.u(101), 'Anna', pg_temp.u(205), null), (pg_temp.u(402), pg_temp.u(101), 'Ben', pg_temp.u(202), null),
  (pg_temp.u(403), pg_temp.u(101), 'Olga', pg_temp.u(203), null), (pg_temp.u(404), pg_temp.u(101), 'Cara', null, null),
  (pg_temp.u(405), pg_temp.u(101), 'Rita', null, now()), (pg_temp.u(407), pg_temp.u(102), 'Zoe', null, null);
update public.session_practitioners set public_consent = true where id in (pg_temp.u(401), pg_temp.u(402));
-- Olga gives neither service
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(401), pg_temp.u(301)), (pg_temp.u(101), pg_temp.u(402), pg_temp.u(301)),
  (pg_temp.u(101), pg_temp.u(404), pg_temp.u(301)), (pg_temp.u(101), pg_temp.u(405), pg_temp.u(301)),
  (pg_temp.u(101), pg_temp.u(401), pg_temp.u(302)), (pg_temp.u(101), pg_temp.u(402), pg_temp.u(302)),
  (pg_temp.u(102), pg_temp.u(407), pg_temp.u(303));
insert into public.suppliers (id, workspace_id, supplier_number, name) values
  (pg_temp.u(601), pg_temp.u(101), '1', 'Anna Yoga'), (pg_temp.u(602), pg_temp.u(101), '2', 'Ben Yoga');
-- Anna and Ben have one contract each; Cara has two at once
insert into public.session_practitioner_engagements (id, workspace_id, practitioner_id, kind, valid_from) values
  (pg_temp.u(501), pg_temp.u(101), pg_temp.u(401), 'contractor', '2026-01-01'), (pg_temp.u(502), pg_temp.u(101), pg_temp.u(402), 'contractor', '2026-01-01'),
  (pg_temp.u(504), pg_temp.u(101), pg_temp.u(404), 'owner', '2026-01-01'), (pg_temp.u(505), pg_temp.u(101), pg_temp.u(404), 'contractor', '2026-01-01');
insert into public.session_practitioner_engagement_suppliers (engagement_id, workspace_id, supplier_id) values
  (pg_temp.u(501), pg_temp.u(101), pg_temp.u(601)), (pg_temp.u(502), pg_temp.u(101), pg_temp.u(602)), (pg_temp.u(505), pg_temp.u(101), pg_temp.u(602));

-- ── one lead, kept by the session and the entry ─────────────────────────────────────────────────────────────────────
insert into public.sessions (id, workspace_id, service_id, practitioner_id, starts_at, ends_at, capacity, origin, state)
values (pg_temp.u(701), pg_temp.u(101), pg_temp.u(301), pg_temp.u(401), (pg_temp.d() + time '07:00') at time zone 'Europe/Paris',
        (pg_temp.d() + time '08:00') at time zone 'Europe/Paris', 4, 'single', 'scheduled');
select is(pg_temp.led(pg_temp.u(701)), 't401@0', 'a session written without leaders has its practitioner as the lead');
select is((select engagement_id from public.session_leaders where session_id = pg_temp.u(701)),
          (select engagement_id from public.sessions where id = pg_temp.u(701)), 'the lead''s row has the session''s engagement');
select is((select count(*)::int from public.sessions s where not exists (select 1 from public.session_leaders l
            where l.session_id = s.id and l.position = 0 and l.practitioner_id = s.practitioner_id and l.role = 'teacher')), 0,
          'every session has its lead');
select is((select count(*)::int from public.session_timetable_entries e where not exists (select 1 from public.session_entry_leaders l
            where l.entry_id = e.id and l.position = 0 and l.practitioner_id = e.practitioner_id and l.role = 'teacher')), 0,
          'every timetable entry has its lead');

-- ── the timetable ───────────────────────────────────────────────────────────────────────────────────────────────────
insert into kept select 'main', pg_temp.f(pg_temp.save('09:00', jsonb_build_object('leaders', pg_temp.l('t401', 't402', 'o403'))), 'entry_id')::uuid;
create function pg_temp.k(p text) returns uuid language sql as $f$ select v from kept where k = p $f$;
select is(pg_temp.entry_led(pg_temp.k('main')), 't401@0 t402@1 o403@2', 'an entry keeps its three leaders in order');
select is(pg_temp.led(pg_temp.at_date(pg_temp.k('main'))), 't401@0 t402@1 o403@2', 'the sessions it makes have the three in order');
select is((select count(distinct pg_temp.led(s.id))::int from public.sessions s where s.entry_id = pg_temp.k('main')), 1, 'every date has them');
select is((select string_agg(coalesce(right(engagement_id::text, 3), '-'), ' ' order by position) from public.session_leaders
            where session_id = pg_temp.at_date(pg_temp.k('main'))), '501 502 -', 'each teacher has the engagement in force, an organiser none');

select is(pg_temp.f(pg_temp.save('09:00', jsonb_build_object('leaders', pg_temp.l('o403', 't401'))), 'x'), 'DKO01 lead_not_teacher', 'the first is a teacher');
select is(pg_temp.f(pg_temp.save('09:00', '{"leaders": []}'), 'x'), 'DKO01 lead_not_teacher', 'a class has a lead');
select is(pg_temp.f(pg_temp.save('09:00', '{"leaders": [{"role": "teacher"}]}'), 'x'), 'DKO01 leaders_malformed', 'a leader is named');
select is(pg_temp.f(pg_temp.save('11:00', jsonb_build_object('leaders', pg_temp.l('t401', 'o401'))), 'x'), 'DKO01 leader_twice', 'nobody leads a class twice');
select is(pg_temp.f(pg_temp.save('11:00', jsonb_build_object('leaders', pg_temp.l('t401', 't405'))), 'x'), 'DKO01 leader_not_active', 'a retired practitioner leads nothing new');
select is(pg_temp.f(pg_temp.save('11:00', jsonb_build_object('leaders', pg_temp.l('t401', 'o407'))), 'x'), 'DKO01 leader_not_active', 'nor does one of another business');
select is(pg_temp.f(pg_temp.save('11:00', jsonb_build_object('leaders', pg_temp.l('t401', 't403'))), 'x'), 'DKO01 leader_service', 'a teacher gives the service');
select is(pg_temp.f(pg_temp.save('11:00', jsonb_build_object('leaders', pg_temp.l('t401', 't402'), 'practitioner_id', pg_temp.u(402))), 'x'),
          'DKO01 lead_differs', 'the practitioner named beside the leaders is the lead');
insert into public.setting_values (workspace_id, scope, key, value) values (pg_temp.u(101), 'workspace', 'sessions.max_leaders', '2');
select is(pg_temp.f(pg_temp.save('11:00', jsonb_build_object('leaders', pg_temp.l('t401', 't402', 'o403'))), 'x'), 'DKO01 too_many_leaders', 'at most as many as the business set');
delete from public.setting_values where workspace_id = pg_temp.u(101) and key = 'sessions.max_leaders';

-- ── nobody is taken twice ───────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.save('09:30', jsonb_build_object('practitioner_id', pg_temp.u(402))), 'x'), 'ERR DKO02 practitioner_taken',
          'a co-teacher is taken: they lead no other class then');
select is(pg_temp.f(pg_temp.save('09:30', jsonb_build_object('leaders', pg_temp.l('t404', 't402'))), 'x'), 'DKO02 leader_taken', 'nor teach with someone else');
select is(pg_temp.f(pg_temp.save('09:30', jsonb_build_object('leaders', pg_temp.l('t404', 'o403'))), 'x'), 'DKO02 leader_taken', 'an organiser is in one place too');
select ok(public.session_practitioner_taken(pg_temp.u(101), pg_temp.u(403),
            (select occupied from public.sessions where id = pg_temp.at_date(pg_temp.k('main')))), 'who is taken reads the organisers');
select ok(not public.session_practitioner_taken(pg_temp.u(101), pg_temp.u(403),
            (select occupied from public.sessions where id = pg_temp.at_date(pg_temp.k('main'))), pg_temp.at_date(pg_temp.k('main'))),
          'the session itself aside');
insert into kept select 'cara', pg_temp.f(pg_temp.save('11:00', jsonb_build_object('leaders', pg_temp.l('t401', 't404'))), 'entry_id')::uuid;
select is(pg_temp.f(pg_temp.save('09:30', jsonb_build_object('leaders', pg_temp.l('t401', 't404')), pg_temp.k('cara')), 'x'), 'ERR DKO02 practitioner_taken',
          'a class moved to where its lead is taken is refused');

-- ── an older app names the practitioner alone ───────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.save('11:00', jsonb_build_object('practitioner_id', pg_temp.u(402)), pg_temp.k('cara')), 'entry_id'), pg_temp.k('cara')::text,
          'an entry is saved without leaders');
select is(pg_temp.entry_led(pg_temp.k('cara')) || ' / ' || pg_temp.led(pg_temp.at_date(pg_temp.k('cara'))), 't402@0 t404@1 / t402@0 t404@1',
          'the lead changes and the others stay');
select is(pg_temp.f(pg_temp.save('11:00', jsonb_build_object('practitioner_id', pg_temp.u(404)), pg_temp.k('cara')), 'entry_id'), pg_temp.k('cara')::text,
          'a co-teacher becomes the lead');
select is(pg_temp.entry_led(pg_temp.k('cara')) || ' / ' || pg_temp.led(pg_temp.at_date(pg_temp.k('cara'))), 't404@0 / t404@0', 'and is there once');
select is(pg_temp.f(pg_temp.save('11:00', jsonb_build_object('leaders', pg_temp.l('t401', 't404')), pg_temp.k('cara')), 'entry_id'), pg_temp.k('cara')::text,
          'two teachers again');

-- ── engagements ─────────────────────────────────────────────────────────────────────────────────────────────────────
select is((select engagement_id from public.session_leaders where session_id = pg_temp.at_date(pg_temp.k('cara')) and position = 1), null,
          'two engagements in force: nothing is guessed for a co-teacher');
select is((select count(*)::int from jsonb_array_elements(pg_temp.run_as(1, format('select public.session_engagement_open_v1(%L)::text', pg_temp.u(101)))::jsonb) x
            where x ->> 'session_id' = pg_temp.at_date(pg_temp.k('cara'))::text and x ->> 'practitioner_id' = pg_temp.u(404)::text
              and jsonb_array_length(x -> 'choices') = 2), 1, 'the co-teacher''s open engagement is listed with its choices');
select is(pg_temp.f(pg_temp.run_as(1, format('select public.session_engagement_set_v1(%L, %L, %L, null, %L)::text', pg_temp.u(101),
            pg_temp.at_date(pg_temp.k('cara')), pg_temp.u(505), pg_temp.u(404))), 'engagement_id'), pg_temp.u(505)::text, 'and is chosen for them');
select is((select string_agg(right(engagement_id::text, 3), ' ' order by position) from public.session_leaders where session_id = pg_temp.at_date(pg_temp.k('cara'))),
          '501 505', 'the lead keeps their own');
select is(pg_temp.run_as(1, format('select public.session_engagement_set_v1(%L, %L, %L, null, %L)::text', pg_temp.u(101),
            pg_temp.at_date(pg_temp.k('cara')), pg_temp.u(501), pg_temp.u(404))), 'ERR DKO01 engagement_not_in_force', 'never another''s engagement');
select is(pg_temp.f(pg_temp.run_as(1, format('select public.session_engagement_set_v1(%L, %L, %L, null, %L)::text', pg_temp.u(101),
            pg_temp.at_date(pg_temp.k('main')), pg_temp.u(501), pg_temp.u(403))), 'x'), 'DKO01 leader_unknown', 'an organiser has none');
select is(pg_temp.f(pg_temp.run_as(1, format('select public.session_engagement_set_v1(%L, %L, %L)::text', pg_temp.u(101),
            pg_temp.at_date(pg_temp.k('cara')), pg_temp.u(501))), 'engagement_id'), pg_temp.u(501)::text, 'without a teacher named it is the lead''s, as before');
select is(pg_temp.f(pg_temp.except_date(pg_temp.k('cara'), 0, jsonb_build_object('kind', 'restaffed', 'practitioner_id', pg_temp.u(404))), 'entry_id'),
          pg_temp.k('cara')::text, 'the co-teacher replaces the lead on one date');
select is((select string_agg(left(role, 1) || right(practitioner_id::text, 3) || ' ' || right(engagement_id::text, 3), ' ' order by position)
             from public.session_leaders where session_id = pg_temp.at_date(pg_temp.k('cara'))), 't404 505', 'one row, with the engagement chosen before');

-- ── one date ────────────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.except_date(pg_temp.k('main'), 1, jsonb_build_object('kind', 'restaffed', 'leaders', pg_temp.l('t402', 'o403'))), 'entry_id'),
          pg_temp.k('main')::text, 'one date has its own leaders');
select is(pg_temp.led(pg_temp.at_date(pg_temp.k('main'), 1)) || ' / ' || pg_temp.led(pg_temp.at_date(pg_temp.k('main'), 2)), 't402@0 o403@1 / t401@0 t402@1 o403@2',
          'the others keep the entry''s');
do $$ begin perform public.session_generate(pg_temp.k('main'), pg_temp.d(3)); end $$;
select is(pg_temp.led(pg_temp.at_date(pg_temp.k('main'), 1)), 't402@0 o403@1', 'made again, the date keeps its own');
select is(pg_temp.f(pg_temp.except_date(pg_temp.k('main'), 1, null), 'entry_id'), pg_temp.k('main')::text, 'the exception is taken back');
select is(pg_temp.led(pg_temp.at_date(pg_temp.k('main'), 1)), 't401@0 t402@1 o403@2', 'and the date has the entry''s again');

select is(pg_temp.book(pg_temp.at_date(pg_temp.k('main')), 211) || pg_temp.book(pg_temp.at_date(pg_temp.k('main')), 212), 'bookedbooked', 'two people book');
select is(pg_temp.except_date(pg_temp.k('main'), 0, '{"kind": "places", "capacity": 1}'), 'ERR DKO01 {"booked": 2, "reason": "places_booked"}',
          'fewer places than are booked are refused, and how many are');
select is(pg_temp.f(pg_temp.except_date(pg_temp.k('main'), 0, '{"kind": "places", "capacity": 2}'), 'entry_id'), pg_temp.k('main')::text, 'as many as are booked');
select is(pg_temp.book(pg_temp.at_date(pg_temp.k('main')), 213), 'waiting', 'closes the booking: the next person waits');
select is((select string_agg(capacity::text, ' ' order by recurrence_date) from public.sessions where entry_id = pg_temp.k('main') and recurrence_date <= pg_temp.d(1)),
          '2 4', 'the other dates keep their places');
do $$ begin perform public.session_generate(pg_temp.k('main'), pg_temp.d(3)); end $$;
select is((select capacity from public.sessions where id = pg_temp.at_date(pg_temp.k('main'))), 2, 'made again, the date keeps its places');
select is(pg_temp.f(pg_temp.save('09:00', jsonb_build_object('leaders', pg_temp.l('t401', 't402')), pg_temp.k('main')), 'sessions.affected'), '[]',
          'a co-leader changes on a booked date too');
select is(pg_temp.led(pg_temp.at_date(pg_temp.k('main'))) || ' ' || (select count(*) from public.session_notices where kind = 'session_moved'), 't401@0 t402@1 0',
          'and nobody booked is told');
select is(pg_temp.f(pg_temp.save('09:00', jsonb_build_object('leaders', pg_temp.l('t401', 't402', 'o403')), pg_temp.k('main')), 'entry_id'), pg_temp.k('main')::text, 'Olga is back');
select is(pg_temp.f(pg_temp.except_date(pg_temp.k('main'), 0, null), 'entry_id'), pg_temp.k('main')::text, 'the places of the date are given back');
select is((select state from public.session_bookings where session_id = pg_temp.at_date(pg_temp.k('main')) and member_id = pg_temp.u(213)), 'booked',
          'and the person waiting has one');

insert into kept select 'twenty', pg_temp.f(pg_temp.save('14:00', jsonb_build_object('leaders', pg_temp.l('t401', 't402'), 'capacity', 19)), 'entry_id')::uuid;
select is((select string_agg(distinct pg_temp.book(pg_temp.at_date(pg_temp.k('twenty')), 210 + n), '') from generate_series(1, 19) n), 'booked', 'every place is booked');
select is(pg_temp.book(pg_temp.at_date(pg_temp.k('twenty')), 230), 'waiting', 'several leaders make no more places: the next waits');

-- ── a draft of the timetable ────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.run_as(1, format('select public.session_change_set_save(%L, null, null, ''Autumn'', %L)::text', pg_temp.u(101),
            '[{"kind": "entry", "entry": {"leaders": "Anna"}}]')), 'ERR DKO01 item_malformed', 'a draft whose leaders are no list is refused');
insert into kept select 'draft', pg_temp.f(pg_temp.run_as(1, format('select public.session_change_set_save(%L, null, null, ''Autumn'', %L)::text', pg_temp.u(101),
  jsonb_build_array(jsonb_build_object('kind', 'entry', 'entry', jsonb_build_object('service_id', pg_temp.u(301), 'weekday', extract(isodow from pg_temp.d()),
    'starts_local', '16:00', 'valid_from', pg_temp.d(), 'capacity', 4, 'leaders', pg_temp.l('t402', 'o403')))))), 'set_id')::uuid;
select is(pg_temp.entry_led((pg_temp.f(pg_temp.run_as(1, format('select public.session_change_set_publish(%L, %L, 1, %L)::text', pg_temp.u(101), pg_temp.k('draft'),
            pg_temp.u(901))), 'applied.0.entry_id'))::uuid), 't402@0 o403@1', 'published, the entry has its leaders');

-- ── the rows themselves ─────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.server(format('update public.session_leaders set practitioner_id = %L where session_id = %L and position = 0 returning ''x''',
            pg_temp.u(404), pg_temp.u(701))), 'x'), 'DKO01 lead_differs', 'a lead who is not the session''s practitioner is refused');
select is(pg_temp.f(pg_temp.server(format('delete from public.session_leaders where session_id = %L and position = 1 returning ''x''',
            pg_temp.at_date(pg_temp.k('main')))), 'x'), 'DKO01 leaders_order', 'the order has no hole');
insert into public.sessions (id, workspace_id, service_id, practitioner_id, starts_at, ends_at, capacity, origin, state)
values (pg_temp.u(702), pg_temp.u(101), pg_temp.u(302), pg_temp.u(401), (pg_temp.d() + time '18:00') at time zone 'Europe/Paris',
        (pg_temp.d() + time '19:00') at time zone 'Europe/Paris', 1, 'appointment', 'scheduled');
select is(pg_temp.f(pg_temp.server(format('select public.session_leaders_write(%L, %L)::text', pg_temp.u(702), pg_temp.l('t401', 't402'))), 'x'),
          'DKO01 appointment_one_leader', 'an appointment has exactly one');
select is(pg_temp.run_as(6, format('insert into public.session_leaders (workspace_id, session_id, practitioner_id, role, position) values (%L, %L, %L, ''teacher'', 1) returning ''x''',
            pg_temp.u(101), pg_temp.u(701), pg_temp.u(402))), 'ERR 42501', 'nobody writes a leader directly');
select is(pg_temp.run_as(4, 'select (select count(*) from public.session_leaders) + (select count(*) from public.session_entry_leaders)'), '0', 'another business reads nothing');
select isnt(pg_temp.run_as(6, 'select count(*) from public.session_leaders'), '0', 'a member reads who leads, as the sessions themselves');
select is(pg_temp.run_as(6, 'select count(*) from public.session_leaders', '{"client_id": "assistant"}'), '0', 'an assistant does not');

-- ── who gives, who reads ────────────────────────────────────────────────────────────────────────────────────────────
select is((select string_agg(right(practitioner_id::text, 3) || right(engagement_id::text, 3) || role || position, ' ' order by position)
             from public.session_given_by(pg_temp.at_date(pg_temp.k('main')))), '401501teacher0 402502teacher1', 'the teachers give it, never an organiser');
create function pg_temp.day(n int, p_more jsonb default '{}') returns jsonb language sql as $f$
  select x from jsonb_array_elements(pg_temp.run_as(n, format('select public.session_my_day_v1(%L, %L, %L, true)::text', pg_temp.u(101),
    pg_temp.d()::timestamptz, pg_temp.d()::timestamptz + interval '1 day'))::jsonb) x where x ->> 'session_id' = pg_temp.at_date(pg_temp.k('main'))::text
$f$;
select is(pg_temp.day(2) ->> 'practitioner', 'Anna', 'a co-teacher finds the class in their day, under the lead''s name as before');
select is((select string_agg(x ->> 'name' || ' ' || (x ->> 'role'), ', ') from jsonb_array_elements(pg_temp.day(3) -> 'leaders') x),
          'Anna teacher, Ben teacher, Olga organiser', 'an organiser too, with everybody who leads');
select is(pg_temp.run_as(6, format('select jsonb_array_length(public.session_my_day_v1(%L, %L, %L, true))', pg_temp.u(101), pg_temp.d()::timestamptz,
            pg_temp.d()::timestamptz + interval '1 day')), '0', 'whoever leads nothing finds nothing');
select is(pg_temp.f(pg_temp.run_as(3, format('select public.session_roster_v1(%L, %L)::text', pg_temp.u(101), pg_temp.at_date(pg_temp.k('main')))), 'leaders.2.name'), 'Olga',
          'the organiser reads the roster, which names the leaders');
select is(pg_temp.f(pg_temp.run_as(3, format('select public.session_note_v1(%L, %L)::text', pg_temp.u(101), pg_temp.at_date(pg_temp.k('main')))), 'x'), 'DKO14 not_assigned',
          'and never the session''s note');
select isnt(left(pg_temp.run_as(2, format('select public.session_note_v1(%L, %L)::text', pg_temp.u(101), pg_temp.at_date(pg_temp.k('main')))), 3), 'ERR', 'a co-teacher reads it');
-- what the server's own functions answer while person [n] asks
create function pg_temp.asked_by(n int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute p_sql into v;
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
select is(pg_temp.asked_by(3, format('select public.client_record_access(%L, %L)', pg_temp.u(101), pg_temp.u(211))) || ' '
          || pg_temp.asked_by(3, format('select public.session_client_is_mine(%L, %L)', pg_temp.u(101), pg_temp.u(211))), 'null false', 'an organiser opens no client''s record');
select is(pg_temp.asked_by(2, format('select public.session_client_is_mine(%L, %L)', pg_temp.u(101), pg_temp.u(211))), 'true', 'a co-teacher''s clients are theirs');

-- ── the class directory ─────────────────────────────────────────────────────────────────────────────────────────────
do $$ begin perform pg_temp.run_as(1, format('select public.class_publish_v1(%L, ''listing'', %L, ''members'')', pg_temp.u(101), pg_temp.at_date(pg_temp.k('main')))); end $$;
create function pg_temp.feed(n int, p_ws uuid default null) returns text language sql as $f$
  select (select string_agg(l ->> 'name', ', ') from jsonb_array_elements(x -> 'leaders') l) || ' by ' || (x ->> 'teacher')
    from jsonb_array_elements(pg_temp.run_as(n, format('select (public.class_feed_v1(%L) -> ''items'')::text', p_ws))::jsonb) x
   where x ->> 'id' = pg_temp.at_date(pg_temp.k('main'))::text
$f$;
select is(pg_temp.feed(6), 'Anna, Ben by Anna', 'the public reads the names of those who agreed');
select is(pg_temp.feed(1, pg_temp.u(101)), 'Anna, Ben, Olga by Anna', 'the business reads all of them');

-- ── what the pages edit ─────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.run_as(1, format('select public.session_entry_leaders_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.k('main'), pg_temp.d())), 'date.booked')
          || ' ' || pg_temp.f(pg_temp.run_as(1, format('select public.session_entry_leaders_v1(%L, %L)::text', pg_temp.u(101), pg_temp.k('main'))), 'max_leaders'), '3 6',
          'whoever plans reads the leaders, the most there may be, and what one date has booked');
select is(pg_temp.f(pg_temp.run_as(6, format('select public.session_entry_leaders_v1(%L, %L)::text', pg_temp.u(101), pg_temp.k('main'))), 'x'), 'ERR DKN01 not_allowed', 'nobody else');

-- ── two teachers earn apart ─────────────────────────────────────────────────────────────────────────────────────────
insert into public.session_fee_rules (workspace_id, engagement_id, basis, amount_minor, currency, valid_from) values
  (pg_temp.u(101), pg_temp.u(501), 'session', 5000, 'EUR', '2026-01-01'), (pg_temp.u(101), pg_temp.u(502), 'session', 3000, 'EUR', '2026-01-01');
create function pg_temp.last_month() returns date language sql as $f$ select (date_trunc('month', public.workspace_today(pg_temp.u(101))::timestamp) - interval '1 month')::date $f$;
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, category_ids, price_minor, currency)
values (pg_temp.u(801), pg_temp.u(101), 'session_pass', 'Pass', 10, 180, '{}', 12000, 'EUR');
insert into public.sessions (id, workspace_id, service_id, practitioner_id, starts_at, ends_at, capacity, origin, state, offered_price_minor, currency)
values (pg_temp.u(703), pg_temp.u(101), pg_temp.u(301), pg_temp.u(401), (pg_temp.d() + time '20:00') at time zone 'Europe/Paris',
        (pg_temp.d() + time '21:00') at time zone 'Europe/Paris', 4, 'single', 'scheduled', 1500, 'EUR');
do $$ begin
  perform public.session_leaders_write(pg_temp.u(703), pg_temp.l('t401', 't402', 'o403'));
  perform pg_temp.run_as(1, format('select public.session_entitlement_grant_v1(%L, %L, %L, %L, ''kept'')::text', pg_temp.u(101), pg_temp.u(902), pg_temp.u(211), pg_temp.u(801)));
  perform pg_temp.book(pg_temp.u(703), 211);
end $$;
select is((select count(*)::int from public.session_entitlement_uses u join public.session_bookings b on b.id = u.booking_id where b.session_id = pg_temp.u(703)), 1,
          'the class is used once, whoever leads it');
-- the class was held last month
update public.sessions set starts_at = (pg_temp.last_month() + time '10:00') at time zone 'Europe/Paris', ends_at = (pg_temp.last_month() + time '11:00') at time zone 'Europe/Paris'
 where id = pg_temp.u(703);
update public.session_bookings set state = 'attended', checked_in_at = now(), checked_in_via = 'roster' where session_id = pg_temp.u(703);
update public.sessions set state = 'completed' where id = pg_temp.u(703);
select is((select string_agg(pg_temp.f(pg_temp.run_as(1, format('select public.session_fee_statement_propose_v1(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(s),
            pg_temp.last_month(), pg_temp.u(s + 310))), 'statement.total_minor'), ' ' order by s) from (values (601), (602)) v(s)), '5000 3000', 'two suppliers, each their own fee');
select is((select string_agg(right(l.practitioner_id::text, 3) || ':' || l.attended, ' ' order by l.practitioner_id) from public.session_fee_lines l where l.session_id = pg_temp.u(703)),
          '401:1 402:1', 'two lines, the attendance counted once on each');

-- ── what was held stays ─────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.server(format('delete from public.session_leaders where session_id = %L and position = 2 returning ''x''', pg_temp.u(703))), 'x'),
          'DKO01 leaders_frozen', 'a class held keeps who led it');
select is(pg_temp.run_as(1, format('select public.session_engagement_set_v1(%L, %L, %L, null, %L)::text', pg_temp.u(101), pg_temp.u(703), pg_temp.u(502), pg_temp.u(401))),
          'ERR DKO01 engagement_frozen', 'and under what');

-- ── the hours shared with a teacher's own business ──────────────────────────────────────────────────────────────────
insert into public.party_links (id, workspace_id, subject_kind, practitioner_id, target_workspace_id, state, request_id, requested_at, decided_at, hours_shared_at)
select pg_temp.u(210 + p), pg_temp.u(101), 'teacher', pg_temp.u(p), pg_temp.u(102), 'confirmed', gen_random_uuid(), now() - interval '70 days', now() - interval '70 days', now() from (values (402), (403)) v(p);
-- the business is the supplier the co-teacher comes through
insert into public.party_links (workspace_id, subject_kind, supplier_id, target_workspace_id, state, request_id, requested_at, decided_at)
select l.workspace_id, 'supplier', l.supplier_id, pg_temp.u(102), 'confirmed', gen_random_uuid(), now(), now()
  from public.session_practitioner_engagement_suppliers l join public.session_practitioner_engagements e on e.id = l.engagement_id where e.practitioner_id = pg_temp.u(402);
select is((select string_agg((x ->> 'teacher') || ' ' || jsonb_array_length(x -> 'classes'), ', ' order by x ->> 'teacher')
             from jsonb_array_elements(pg_temp.run_as(4, format('select public.party_link_hours_v1(%L, %L, %L, %L)::text', pg_temp.u(102), pg_temp.u(101),
               pg_temp.last_month(), pg_temp.last_month() + 27))::jsonb) x), 'Ben 1, Olga 0', 'a co-teacher''s hours count the class they taught, an organiser''s do not');

-- ── who cannot come, and who leaves ─────────────────────────────────────────────────────────────────────────────────
create function pg_temp.away(n int) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.session_substitute_request_v1(%L, %L, gen_random_uuid(), ''ill'')::text', pg_temp.u(101), pg_temp.at_date(pg_temp.k('main'))))
$f$;
select is(pg_temp.f(pg_temp.away(5), 'pending'), 'true', 'the lead asks for a substitute');
select is(pg_temp.f(pg_temp.away(2), 'pending'), 'true', 'a co-teacher who cannot come either is heard as well');
select is(pg_temp.f(pg_temp.away(2), 'x'), 'DKO14 asked', 'each of them once');
select is(pg_temp.f(pg_temp.away(6), 'x'), 'DKO14 unknown', 'whoever does not lead it asks nothing');
update public.members set status = 'exited' where id = pg_temp.u(203);
select ok((select (payload #>> '{teachers,0,future}')::int > 0 from public.events
            where workspace_id = pg_temp.u(101) and type = 'member_roles_left' and subject_member_id = pg_temp.u(203)), 'whoever leaves is said with the classes they still help to lead');

select * from finish();
rollback;
