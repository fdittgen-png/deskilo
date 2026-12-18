-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4182 (1197): a customer's client record. A practitioner reads a customer's operational notes around an appointment
-- with the customer that someone else booked, or that the customer attended; a booking the practitioner made themself,
-- and nothing more, opens nothing. Outside the window only an assignment opens the record; a sensitive note is read only
-- by its author, an assigned practitioner and the administrator. Every read is recorded with its path; a refusal says only
-- that the page is closed. A sensitive record needs a policy; a note is written over the revision it was read at; a
-- consent is versioned and withdrawn by a new version; a request id answers once. No table is read or written directly.
-- Rolled back.
begin;
select plan(67);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00041820' || lpad(n::text, 4, '0'))::uuid;
$$;
-- as person n: the statement's text, or the refusal's state and sentence
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    v := 'ERR ' || sqlstate || ' ' || sqlerrm;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
create function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k else p end
$f$;
-- a booking of [p_member] in [p_session], made by person [p_by] (its creator is whoever was signed in)
create function pg_temp.book(p_by int, p_session int, p_member int, p_state text, p_checked_in_by int default null)
returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(p_by), 'role', 'authenticated')::text, true);
  insert into public.session_bookings (workspace_id, session_id, member_id, state, checked_in_at, checked_in_by,
                                       checked_in_via)
  values (pg_temp.u(101), pg_temp.u(p_session), pg_temp.u(p_member), p_state,
          case when p_checked_in_by is not null then now() - interval '30 days' end,
          case when p_checked_in_by is not null then pg_temp.u(p_checked_in_by) end,
          case when p_checked_in_by = p_member then 'me' when p_checked_in_by is not null then 'roster' end);
  perform set_config('request.jwt.claims', '', true);
end $f$;
-- an appointment of Pia's starting [p_days] days from now (negative: in the past)
create function pg_temp.appointment(p_session int, p_days int) returns void language sql as $f$
  insert into public.sessions (id, workspace_id, service_id, practitioner_id, starts_at, ends_at, capacity, origin, state)
  values (pg_temp.u(p_session), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501),
          date_trunc('hour', now()) + make_interval(days => p_days), date_trunc('hour', now()) + make_interval(days => p_days)
          + interval '1 hour', 1, 'appointment', case when p_days < 0 then 'completed' else 'scheduled' end)
$f$;
create function pg_temp.read_sql(p_record int) returns text language sql immutable as $f$
  select format('select public.client_record_read_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(p_record))
$f$;
create function pg_temp.reads(p_reader int, p_member int, p_path text) returns int language sql as $f$
  select count(*)::int from public.client_record_reads r
   where r.reader_member_id = pg_temp.u(p_reader) and r.member_id = pg_temp.u(p_member) and r.reach = p_path
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 the owner (the record administrator); 2 Pia and 3 Ugo, practitioners; 4 Carla, 6 Dan, 7 Eve, 8 Fay, 9 Gil, customers;
-- 5 Sam, an admin who books; 10 someone of no business
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'cr4182-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 10) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Practice Records', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "sessions": true, "clientRecords": true, "moneyTab": true, "invoicing": true, "accountingBook": true}',
   '{"member": ["readClientRecords", "writeClientRecords"], "admin": ["manageBilling"]}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n = 5, 'active', '2026-01-01'
  from generate_series(1, 9) n;
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Consultation', 0, 60, 'appointment', 1, 'online');
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values
  (pg_temp.u(501), pg_temp.u(101), 'Pia', pg_temp.u(202)), (pg_temp.u(502), pg_temp.u(101), 'Ugo', pg_temp.u(203));
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301));
-- Carla: to come, booked by herself. Dan: to come, booked by Pia, nothing more. Eve: two months ago, booked by Sam.
-- Fay: a month ago, booked by Pia, attended with Fay's own check-in. Gil: fourteen months ago, booked by Sam.
-- Dan again, another session: booked by Pia and checked in by Pia herself.
do $d$ begin perform pg_temp.appointment(601, 3), pg_temp.appointment(602, 4), pg_temp.appointment(603, -60),
       pg_temp.appointment(604, -30), pg_temp.appointment(605, -425), pg_temp.appointment(606, -20); end $d$;
do $d$ begin perform pg_temp.book(4, 601, 204, 'booked'), pg_temp.book(2, 602, 206, 'booked'), pg_temp.book(5, 603, 207, 'attended', 207),
       pg_temp.book(2, 604, 208, 'attended', 208), pg_temp.book(5, 605, 209, 'attended', 209),
       pg_temp.book(2, 606, 206, 'attended', 202); end $d$;
insert into public.retention_policies (id, workspace_id, name, basis, category) values
  (pg_temp.u(701), pg_temp.u(101), 'Care notes', 'The practice''s own rule', 'sensitive');

-- ── records, by the administrator ───────────────────────────────────────────────────────────────────────────────────
create function pg_temp.create_sql(p_req int, p_member int, p_category text, p_policy uuid default null) returns text
language sql immutable as $f$
  select format('select public.client_record_create_v1(%L, %L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req),
                pg_temp.u(p_member), 'Follow-up', p_category, p_policy)
$f$;
select is(pg_temp.f(pg_temp.run_as(1, pg_temp.create_sql(901, 204, 'operational')), 'revision'), '1',
          'the administrator opens an operational record for Carla');
select is(pg_temp.f(pg_temp.run_as(1, pg_temp.create_sql(901, 204, 'operational')), 'replayed'), 'true',
          'the same request sent again is answered once, replayed');
select is((select count(*)::int from public.client_records where member_id = pg_temp.u(204)), 1, 'and makes no second record');
select alike(pg_temp.run_as(1, pg_temp.create_sql(901, 206, 'operational')), 'ERR DKG07%',
            'the same request id with another body is refused');
select alike(pg_temp.run_as(1, pg_temp.create_sql(902, 204, 'sensitive')), 'ERR DKX06%',
            'a sensitive record without a policy is refused before anything is stored');
select is((select count(*)::int from public.client_records where category = 'sensitive'), 0, 'and nothing is stored');
select is(pg_temp.f(pg_temp.run_as(1, pg_temp.create_sql(903, 204, 'sensitive', pg_temp.u(701))), 'revision'), '1',
          'a sensitive record under its policy is opened');
update public.client_records set id = pg_temp.u(801) where member_id = pg_temp.u(204) and category = 'operational';
update public.client_records set id = pg_temp.u(802) where member_id = pg_temp.u(204) and category = 'sensitive';
do $d$ begin perform pg_temp.f(pg_temp.run_as(1, pg_temp.create_sql(904, 207, 'operational')), 'id'); end $d$;
do $d$ begin perform pg_temp.f(pg_temp.run_as(1, pg_temp.create_sql(905, 208, 'operational')), 'id'); end $d$;
do $d$ begin perform pg_temp.f(pg_temp.run_as(1, pg_temp.create_sql(906, 209, 'sensitive', pg_temp.u(701))), 'id'); end $d$;
do $d$ begin perform pg_temp.f(pg_temp.run_as(1, pg_temp.create_sql(907, 206, 'operational')), 'id'); end $d$;
update public.client_records set id = pg_temp.u(803) where member_id = pg_temp.u(207);
update public.client_records set id = pg_temp.u(804) where member_id = pg_temp.u(208);
update public.client_records set id = pg_temp.u(805) where member_id = pg_temp.u(209);
update public.client_records set id = pg_temp.u(806) where member_id = pg_temp.u(206);

create function pg_temp.note_sql(p_req int, p_record int, p_note int, p_expected int, p_category text, p_body text)
returns text language sql immutable as $f$
  select format('select public.client_record_note_write_v1(%L, %L, %L, %L, %L, %L, %L)::text', pg_temp.u(101),
                pg_temp.u(p_req), pg_temp.u(p_record), pg_temp.u(p_note), p_expected, p_category, p_body)
$f$;
select is(pg_temp.f(pg_temp.run_as(1, pg_temp.note_sql(911, 801, 851, 0, 'operational', 'Prefers mornings')), 'revision'), '1',
          'the administrator writes an operational note');
select is(pg_temp.f(pg_temp.run_as(1, pg_temp.note_sql(912, 802, 852, 0, 'sensitive', 'Synthetic sensitive line')), 'revision'),
          '1', 'and a sensitive note in the sensitive record');
do $d$ begin perform pg_temp.run_as(1, pg_temp.note_sql(913, 803, 853, 0, 'operational', 'Eve note')); end $d$;
do $d$ begin perform pg_temp.run_as(1, pg_temp.note_sql(914, 804, 854, 0, 'operational', 'Fay note')); end $d$;
do $d$ begin perform pg_temp.run_as(1, pg_temp.note_sql(915, 806, 856, 0, 'operational', 'Dan note')); end $d$;

-- ── who reads ───────────────────────────────────────────────────────────────────────────────────────────────────────
select is(jsonb_array_length(pg_temp.run_as(2, pg_temp.read_sql(801))::jsonb -> 'notes'), 1,
          'Pia reads Carla''s record: an appointment to come that Carla booked herself');
select is(pg_temp.reads(202, 204, 'appointment_upcoming'), 1, 'and the read is recorded with its path');
select is(pg_temp.run_as(2, pg_temp.read_sql(806)), 'ERR DKN01 this page is closed to you',
          'an appointment Pia booked herself for Dan, and nothing more, opens nothing');
select is(jsonb_array_length(pg_temp.run_as(2, pg_temp.read_sql(803))::jsonb -> 'notes'), 1,
          'Eve''s appointment two months ago, booked by the scheduler, opens her record within the window');
select is(pg_temp.reads(202, 207, 'appointment_window'), 1, 'recorded as within the window');
select is(jsonb_array_length(pg_temp.run_as(2, pg_temp.read_sql(804))::jsonb -> 'notes'), 1,
          'Fay''s appointment Pia booked, which Fay attended and checked in to herself, opens her record');
select is(pg_temp.run_as(3, pg_temp.read_sql(801)), 'ERR DKN01 this page is closed to you',
          'Ugo, with the right and no appointment with Carla, is refused');
select is(pg_temp.run_as(2, pg_temp.read_sql(802)), 'ERR DKN01 this page is closed to you',
          'a sensitive record is never opened by an appointment alone');
select is(pg_temp.run_as(2, pg_temp.read_sql(805)), 'ERR DKN01 this page is closed to you',
          'Gil''s last appointment, fourteen months ago, is outside the window');
select is(pg_temp.run_as(2, format('select public.client_record_read_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(899))),
          'ERR DKN01 this page is closed to you', 'a record that does not exist is refused in the very same words');
select is(pg_temp.run_as(10, pg_temp.read_sql(801)), 'ERR DKN01 this page is closed to you',
          'someone of no business is refused in the same words');
select is(pg_temp.run_as(5, pg_temp.read_sql(801)), 'ERR DKN01 this page is closed to you',
          'an admin of the business without the record rights is refused');
select is(jsonb_array_length(pg_temp.run_as(1, pg_temp.read_sql(802))::jsonb -> 'notes'), 1,
          'the administrator reads the sensitive note');
select is(pg_temp.reads(201, 204, 'administrator'), 1, 'recorded as the administrator''s read');

-- the administrator assigns Pia to Gil: the assignment opens Gil's sensitive record
select is(pg_temp.f(pg_temp.run_as(1, format('select public.client_record_assign_v1(%L, %L, %L, %L)::text', pg_temp.u(101),
          pg_temp.u(921), pg_temp.u(209), pg_temp.u(202))), 'ended'), 'false', 'the administrator assigns Pia to Gil');
select is(pg_temp.f(pg_temp.run_as(2, pg_temp.note_sql(922, 805, 855, 0, 'sensitive', 'Pia''s sensitive line')), 'revision'),
          '1', 'assigned, Pia writes a sensitive note in Gil''s record');
select is(jsonb_array_length(pg_temp.run_as(2, pg_temp.read_sql(805))::jsonb -> 'notes'), 1,
          'and reads it by the assignment');
select is(pg_temp.reads(202, 209, 'assignment'), 1, 'recorded as read by the assignment');
do $d$ begin perform pg_temp.run_as(1, format('select public.client_record_assign_v1(%L, %L, %L, %L, true)::text', pg_temp.u(101),
                                pg_temp.u(923), pg_temp.u(209), pg_temp.u(202))); end $d$;
select is(pg_temp.run_as(2, pg_temp.read_sql(805))::jsonb #>> '{notes,0,body}', 'Pia''s sensitive line',
          'the assignment ended, Pia still reads the sensitive note she wrote');
select is(pg_temp.reads(202, 209, 'author'), 1, 'recorded as the author''s read');

-- ── who writes ──────────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.run_as(3, pg_temp.note_sql(931, 801, 861, 0, 'operational', 'Ugo''s line')),
          'ERR DKN01 this page is closed to you', 'Ugo, who cannot reach Carla''s record, adds no operational note to it');
select is(pg_temp.run_as(2, pg_temp.note_sql(932, 802, 862, 0, 'sensitive', 'Pia''s line')),
          'ERR DKN01 this page is closed to you', 'Pia, without sensitive access to Carla, adds no sensitive note');
select is(pg_temp.run_as(2, pg_temp.note_sql(935, 802, 863, 0, 'operational', 'Pia''s ordinary line')),
          'ERR DKN01 this page is closed to you', 'nor an operational note in Carla''s sensitive record');
select is((select count(*)::int from public.client_record_note_revisions
            where note_id in (pg_temp.u(861), pg_temp.u(862), pg_temp.u(863))), 0,
          'and nothing is stored');
select is(pg_temp.f(pg_temp.run_as(2, pg_temp.note_sql(933, 801, 851, 1, 'operational', 'Prefers afternoons')), 'revision'),
          '2', 'Pia corrects the note over the revision she read');
select alike(pg_temp.run_as(1, pg_temp.note_sql(934, 801, 851, 1, 'operational', 'Prefers evenings')), 'ERR DKO05%',
            'a second edit from the same revision is refused');
select is((select string_agg(body, '|' order by revision) from public.client_record_note_revisions
            where note_id = pg_temp.u(851)), 'Prefers mornings|Prefers afternoons', 'and both accepted revisions stay');

-- ── consent ─────────────────────────────────────────────────────────────────────────────────────────────────────────
create function pg_temp.consent_sql(p_req int, p_member int, p_doc text, p_decision text, p_expected int, p_evidence text)
returns text language sql immutable as $f$
  select format('select public.client_consent_record_v1(%L, %L, %L, %L, %L, %L, %L, %L)::text', pg_temp.u(101),
                pg_temp.u(p_req), pg_temp.u(p_member), 'Photos', p_doc, p_decision, p_expected, p_evidence)
$f$;
select is(pg_temp.f(pg_temp.run_as(4, pg_temp.consent_sql(941, 204, 'v1', 'given', 0, null)), 'source'), 'subject',
          'Carla gives her consent herself');
select is(pg_temp.f(pg_temp.run_as(4, pg_temp.consent_sql(941, 204, 'v1', 'given', 0, null)), 'replayed'), 'true',
          'sent again after a lost answer, it is one decision');
select ok(public.client_consent_given(pg_temp.u(101), pg_temp.u(204), 'Photos', 'v1')
          and not public.client_consent_given(pg_temp.u(101), pg_temp.u(204), 'Photos', 'v2'),
          'the consent covers its document version, never a new one');
select alike(pg_temp.run_as(1, pg_temp.consent_sql(942, 206, 'v1', 'given', 0, null)), 'ERR DKO01%',
            'staff recording a consent say where it was given');
select is(pg_temp.f(pg_temp.run_as(1, pg_temp.consent_sql(943, 206, 'v1', 'given', 0, 'Signed paper form')), 'source'), 'staff',
          'staff record Dan''s paper consent, marked as theirs');
select alike(pg_temp.run_as(4, pg_temp.consent_sql(944, 204, 'v1', 'withdrawn', 0, null)), 'ERR DKO05%',
            'a withdrawal over a stale version is refused');
select is(pg_temp.f(pg_temp.run_as(4, pg_temp.consent_sql(945, 204, 'v1', 'withdrawn', 1, null)), 'version'), '2',
          'Carla withdraws: a new version');
select ok(not public.client_consent_given(pg_temp.u(101), pg_temp.u(204), 'Photos', 'v1')
          and (select count(*) from public.client_record_consents where member_id = pg_temp.u(204)) = 2,
          'the withdrawal stops the consent and the decision it ends stays');

-- ── the record policy's terms ─────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.run_as(1, format('select public.retention_policy_terms_v1(%L, %L, %L, 1, %L)::text',
          pg_temp.u(101), pg_temp.u(951), pg_temp.u(701), '{"end_action": "archive"}')), 'version'), '2',
          'the administrator changes how a policy ends its records: a new version');
select alike(pg_temp.run_as(1, format('select public.retention_policy_terms_v1(%L, %L, %L, 1, %L)::text',
          pg_temp.u(101), pg_temp.u(952), pg_temp.u(701), '{"end_action": "erase"}')), 'ERR DKO05%',
          'a change over the version read before is refused');
select alike(pg_temp.run_as(2, format('select public.retention_policy_terms_v1(%L, %L, %L, 2, %L)::text',
          pg_temp.u(101), pg_temp.u(953), pg_temp.u(701), '{"end_action": "erase"}')), 'ERR DKN01%',
          'a practitioner does not administer the policy');

-- ── holds on the client records: their own table, the record administrator's ───────────────────────────────────────
create function pg_temp.hold_sql(p_req int, p_record uuid, p_reason text) returns text language sql immutable as $f$
  select format('select public.client_record_hold_place_v1(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req),
                p_record, p_reason)
$f$;
create function pg_temp.release_sql(p_req int, p_hold uuid) returns text language sql immutable as $f$
  select format('select public.client_record_hold_release_v1(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req),
                p_hold, 'The matter is closed')
$f$;
-- what the list of Carla's records says of [p_record] to person [p_reader]: its held flag, or 'absent'
create function pg_temp.listed_held(p_reader int, p_record int) returns text language sql as $f$
  select coalesce((select case when e ? 'held' then e ->> 'held' else 'absent' end
                     from jsonb_array_elements(pg_temp.run_as(p_reader, format('select public.client_records_of_v1(%L, %L)::text',
                                               pg_temp.u(101), pg_temp.u(204)))::jsonb) e
                    where e ->> 'id' = pg_temp.u(p_record)::text), 'unlisted')
$f$;
select ok(pg_temp.f(pg_temp.run_as(1, pg_temp.hold_sql(961, pg_temp.u(801), 'A dispute')), 'id') is not null,
          'the administrator holds Carla''s operational record');
select alike(pg_temp.run_as(2, pg_temp.hold_sql(962, pg_temp.u(802), 'Mine')), 'ERR DKN01%',
             'a practitioner who reads the record does not hold it');
select alike(pg_temp.run_as(5, pg_temp.release_sql(963, (select id from public.client_record_holds
                                                          where record_id = pg_temp.u(801)))), 'ERR DKN01%',
             'whoever manages billing does not release it');
select ok(public.client_record_held(pg_temp.u(101), pg_temp.u(801)) and not public.client_record_held(pg_temp.u(101), pg_temp.u(802)),
          'the held record is held, the other is not');
select is(pg_temp.listed_held(1, 801) || ',' || pg_temp.listed_held(1, 802), 'true,false',
          'the administrator''s list of Carla''s records says which is held');
select is(pg_temp.listed_held(2, 801), 'absent', 'a practitioner''s list says nothing of holds');
select alike(pg_temp.run_as(1, pg_temp.hold_sql(964, pg_temp.u(801), 'Again')), 'ERR DKX07%',
             'a second hold of the same reach is refused while the first is in place');
select is((select count(*)::int from public.retention_holds where workspace_id = pg_temp.u(101)), 0,
          'nothing reaches the books'' holds');
-- (each command is its own statement: a stable reader in the same statement still sees the rows from before it)
select alike(pg_temp.run_as(1, pg_temp.release_sql(965, (select id from public.client_record_holds
                                                          where record_id = pg_temp.u(801)))), '{%',
             'the administrator releases it');
select ok(not public.client_record_held(pg_temp.u(101), pg_temp.u(801)), 'and the record is held no more');
select alike(pg_temp.run_as(1, pg_temp.release_sql(966, (select id from public.client_record_holds
                                                          where record_id = pg_temp.u(801)))), 'ERR DKX07%',
             'a hold is released once');
select alike(pg_temp.run_as(1, pg_temp.hold_sql(967, null, 'An inspection')), '{%',
             'the administrator holds every record of the business');
select ok(public.client_record_held(pg_temp.u(101), pg_temp.u(802)) and public.client_record_held(pg_temp.u(101), pg_temp.u(805)),
          'which holds each of them');
select is(pg_temp.listed_held(1, 801), 'true', 'and the administrator''s list says so');
select alike(pg_temp.run_as(1, format($q$update public.client_record_holds set released_at = now() where workspace_id = %L
              returning id::text$q$, pg_temp.u(101))), 'ERR 42501%', 'nobody releases a hold directly');
select throws_ok(format('delete from public.client_record_holds where workspace_id = %L', pg_temp.u(101)), 'DKO01', null,
                 'a hold is never deleted on its own');
select alike(pg_temp.run_as(5, format('select public.place_retention_hold(%L, null, null, %L)::text', pg_temp.u(101),
             'A tax audit')), '{%', 'whoever manages billing still holds the books as before');

-- ── no direct door ──────────────────────────────────────────────────────────────────────────────────────────────────
select alike(pg_temp.run_as(1, 'select count(*)::text from public.client_record_note_revisions'), 'ERR 42501%',
            'not even the administrator reads the notes table directly');
select alike(pg_temp.run_as(2, format($q$insert into public.client_records (workspace_id, member_id, purpose, category,
              author_member_id) values (%L, %L, 'x', 'operational', %L) returning id::text$q$, pg_temp.u(101), pg_temp.u(206),
              pg_temp.u(202))), 'ERR 42501%', 'nobody writes a record directly');
select alike(pg_temp.run_as(2, format('select public.client_record_access(%L, %L)', pg_temp.u(101), pg_temp.u(204))),
            'ERR 42501%', 'the access rule is not called directly');

select * from finish();
rollback;
