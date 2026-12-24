-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The disposal of client records: seen first, done by a person, record by record.
-- The preview says what is due on a day of the business's own clock, what a hold keeps, and apart what a person has to
-- review; it shows no purpose and no content and is no read of a record. The run takes the previewed list and judges
-- every record again on today: changed, held, not due, to review and gone are left out and named; the policy's action is
-- done to the others, each in a part of its own, and each act is kept without content. A hold on the books keeps no
-- note, and a disposal touches no invoice. Erasing a membership takes the records along but the held ones, and deleting
-- the business takes them all. Two sessions at once are scripts/client_record_disposal_race.sh. Rolled back.
begin;
select plan(143);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00041831' || lpad(n::text, 4, '0'))::uuid;
$$;
-- the number a made-up id was made from, so that a list of records reads as numbers
create function pg_temp.n(p uuid) returns int language sql immutable as $$ select right(p::text, 4)::int $$;
-- as person n, by an assistant when [p_assistant]: the statement's text, or the refusal's state, sentence and detail
create function pg_temp.run_as(n int, p_sql text, p_assistant boolean default false) returns text language plpgsql as $f$
declare v text; v_detail text;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated')
    || case when p_assistant then jsonb_build_object('client_id', 'an-assistant') else '{}'::jsonb end)::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics v_detail = pg_exception_detail;
    v := btrim('ERR ' || sqlstate || ' ' || sqlerrm || ' ' || coalesce(v_detail, ''));
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
-- the statement as the database's owner, past every grant: the refusal's detail, or done
create function pg_temp.direct(p_sql text) returns text language plpgsql as $f$
declare v_detail text;
begin
  execute p_sql;
  return 'done';
exception when others then
  get stacked diagnostics v_detail = pg_exception_detail;
  return coalesce(nullif(v_detail, ''), sqlerrm);
end $f$;
-- an answer read as an object; a refusal or a missing function reads as an empty one
create function pg_temp.j(p text) returns jsonb language plpgsql immutable as $f$
begin return p::jsonb; exception when others then return '{}'::jsonb; end $f$;
create function pg_temp.closed() returns text language sql immutable as $$ select 'ERR DKN01 this page is closed to you' $$;
create function pg_temp.preview_sql(p_day date default null, p_ws int default 101) returns text language sql immutable as $f$
  select format('select public.client_record_disposal_preview_v1(%L, %L)::text', pg_temp.u(p_ws), p_day)
$f$;
create function pg_temp.run_sql(p_req int, p_list jsonb, p_ws int default 101) returns text language sql immutable as $f$
  select format('select public.client_record_disposal_run_v1(%L, %L, %L)::text', pg_temp.u(p_ws), pg_temp.u(p_req), p_list)
$f$;
-- the records [p_records] as they stand, in the shape the preview gives and the run takes
create function pg_temp.list(variadic p_records int[]) returns jsonb language sql as $f$
  select jsonb_agg(jsonb_build_object('record_id', r.id, 'revision', r.revision, 'policy_version', r.retention_policy_version,
           'note_revisions', (select count(*) from public.client_record_note_revisions n where n.record_id = r.id)) order by x.i)
    from unnest(p_records) with ordinality x(n, i) join public.client_records r on r.id = pg_temp.u(x.n)
$f$;
-- one row of the preview's part [p_part], or null
create function pg_temp.row_of(p_answer text, p_part text, p_record int) returns jsonb language sql immutable as $f$
  select x from jsonb_array_elements(pg_temp.j(p_answer) -> p_part) x where x ->> 'record_id' = pg_temp.u(p_record)::text
$f$;
-- a part of an answer as numbers, each with the word under [p_word]
create function pg_temp.words(p_answer text, p_part text, p_word text) returns text language sql immutable as $f$
  select coalesce(string_agg(pg_temp.n((x ->> 'record_id')::uuid) || ' ' || (x ->> p_word), ', ' order by x ->> 'record_id'), '')
    from jsonb_array_elements(pg_temp.j(p_answer) -> p_part) x
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 the owner; 2 Ada, the record administrator; 3 Rhea, who holds the list of reads and nothing else; 4 Pia, a
-- practitioner Carla is assigned to; 5 Carla, 6 Dan, 7 Eve and 8 Fay, clients; 9 Sam, an administrator of the business
-- with no right on the records; 10 a person outside; 11 the owner of another business, 12 its client
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'cr4183d-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 12) n;
update public.profiles set display_name = 'Carla Example' where id = pg_temp.u(5);
-- the other business lives where its day is not the day of UTC at this very hour
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, street, city, postal_code,
                               vat_regime, vat_regime_confirmed_at, feature_flags) values
  (pg_temp.u(101), 'Practice Disposal', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '1 rue du Test', 'Pézenas', '34120',
   'not_subject', now(), '{"customRoles": true, "clientRecords": true, "services": true, "sessions": true, "moneyTab": true,
                           "invoicing": true, "accountingBook": true, "dataExport": true}'),
  (pg_temp.u(102), 'Far Practice', 'FR', 'EUR',
   case when extract(hour from now() at time zone 'UTC') >= 10 then 'Pacific/Kiritimati' else 'Pacific/Pago_Pago' end,
   pg_temp.u(11), '2 rue du Test', 'Pézenas', '34120', 'not_subject', now(), '{"clientRecords": true}'),
  (pg_temp.u(103), 'Practice Off', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(11), '3 rue du Test', 'Pézenas', '34120',
   'not_subject', now(), '{"clientRecords": false}');
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, subscription_pct, joined_at)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n = 9, 'active', case when n = 5 then 1 else 0 end, '2020-01-01'
  from generate_series(1, 9) n;
insert into public.members (id, workspace_id, user_id, is_owner, status, joined_at) values
  (pg_temp.u(211), pg_temp.u(102), pg_temp.u(11), true, 'active', '2020-01-01'),
  (pg_temp.u(212), pg_temp.u(102), pg_temp.u(12), false, 'active', '2020-01-01'),
  (pg_temp.u(213), pg_temp.u(103), pg_temp.u(11), true, 'active', '2020-01-01');
insert into public.workspace_roles (id, workspace_id, key, permissions, names, active, builtin) values
  (pg_temp.u(301), pg_temp.u(101), 'records', '{administerClientRecords}', '{"en": "Records"}', true, false),
  (pg_temp.u(302), pg_temp.u(101), 'audit', '{auditClientRecords}', '{"en": "Audit"}', true, false),
  (pg_temp.u(303), pg_temp.u(101), 'practice', '{readClientRecords,writeClientRecords,recordClientConsent}', '{"en": "Practice"}', true, false);
insert into public.workspace_role_members (workspace_id, role_id, member_id) values
  (pg_temp.u(101), pg_temp.u(301), pg_temp.u(202)), (pg_temp.u(101), pg_temp.u(302), pg_temp.u(203)),
  (pg_temp.u(101), pg_temp.u(303), pg_temp.u(204));

select is(pg_temp.run_as(2, pg_temp.preview_sql()),
          jsonb_build_object('today', public.workspace_today(pg_temp.u(101)), 'day', public.workspace_today(pg_temp.u(101)),
                             'due', '[]'::jsonb, 'due_total', 0, 'to_review', '[]'::jsonb, 'to_review_total', 0)::text,
          'a business without a policy and without a record has an empty preview');

-- the day of the business, and a noon of a day in its clock
create function pg_temp.today(p_ws int default 101) returns date language sql stable as $$ select public.workspace_today(pg_temp.u(p_ws)) $$;
create function pg_temp.noon(p_day date, p_ws int default 101) returns timestamptz language sql stable as $f$
  select (p_day + time '12:00') at time zone (select w.timezone from public.workspaces w where w.id = pg_temp.u(p_ws))
$f$;
create function pg_temp.year_ago(p_ws int default 101) returns date language sql stable as $$
  select (pg_temp.today(p_ws) - interval '12 months')::date $$;

insert into public.retention_policies (id, workspace_id, name, period_months, basis, category, clock_start, end_action, effective_from, retired_at) values
  (pg_temp.u(501), pg_temp.u(101), 'Anonymised after a year', 12, 'Our rule', 'operational', 'record_date', 'anonymise', null, null),
  (pg_temp.u(502), pg_temp.u(101), 'Erased after a year', 12, 'Our rule', 'operational', 'record_date', 'erase', null, null),
  (pg_temp.u(503), pg_temp.u(101), 'Archived after a year', 12, 'Our rule', 'operational', 'record_date', 'archive', null, null),
  (pg_temp.u(504), pg_temp.u(101), 'Retired', 12, 'Our rule', 'operational', 'record_date', 'erase', null, now()),
  (pg_temp.u(505), pg_temp.u(101), 'From next month', 12, 'Our rule', 'operational', 'record_date', 'erase', pg_temp.today() + 30, null),
  (pg_temp.u(506), pg_temp.u(101), 'No period', null, 'Our rule', 'operational', 'record_date', 'erase', null, null),
  (pg_temp.u(507), pg_temp.u(101), 'Moved on', 120, 'Our rule', 'operational', 'record_date', 'erase', null, null),
  (pg_temp.u(508), pg_temp.u(101), 'A year after the last contact', 12, 'Our rule', 'operational', 'last_contact', 'anonymise', null, null),
  (pg_temp.u(509), pg_temp.u(101), 'Sensitive', 12, 'Our rule', 'sensitive', 'record_date', 'anonymise', null, null),
  (pg_temp.u(511), pg_temp.u(102), 'Far rule', 12, 'Our rule', 'operational', 'record_date', 'erase', null, null);
-- a record of client [p_member] under [p_policy], made at noon of [p_day], by the owner of its business
create function pg_temp.record(p_id int, p_member int, p_policy int, p_day date, p_category text default 'operational', p_ws int default 101)
returns void language sql as $f$
  insert into public.client_records (id, workspace_id, member_id, purpose, category, retention_policy_id, retention_policy_version,
                                     author_member_id, created_at)
  values (pg_temp.u(p_id), pg_temp.u(p_ws), pg_temp.u(p_member), 'Purposemark ' || p_id, p_category, pg_temp.u(p_policy),
          (select version from public.retention_policies where id = pg_temp.u(p_policy)),
          pg_temp.u(case p_ws when 101 then 201 else 211 end), pg_temp.noon(p_day, p_ws))
$f$;
-- revision [p_revision] of a note of the record, written at noon of [p_day]
create function pg_temp.note(p_record int, p_note int, p_revision int, p_day date) returns void language sql as $f$
  insert into public.client_record_note_revisions (workspace_id, record_id, member_id, note_id, revision, category, body,
                                                   corrects_revision, author_member_id, written_by_member_id, written_at)
  select r.workspace_id, r.id, r.member_id, pg_temp.u(p_note), p_revision, 'operational', 'Zqmarkednote', nullif(p_revision - 1, 0),
         r.author_member_id, r.author_member_id, pg_temp.noon(p_day)
    from public.client_records r where r.id = pg_temp.u(p_record)
$f$;
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(310), pg_temp.u(101), 'Consultation', 0, 60, 'appointment', 1, 'online');
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values
  (pg_temp.u(311), pg_temp.u(101), 'Pia', pg_temp.u(204));
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(311), pg_temp.u(310));
-- a session of client [p_member] starting at [p_at], in [p_state], booked as [p_booking]
create function pg_temp.session(p_id int, p_member int, p_at timestamptz, p_state text, p_booking text) returns void language sql as $f$
  insert into public.sessions (id, workspace_id, service_id, practitioner_id, starts_at, ends_at, capacity, origin, state)
  values (pg_temp.u(p_id), pg_temp.u(101), pg_temp.u(310), pg_temp.u(311), p_at, p_at + interval '1 hour', 1, 'appointment', p_state);
  insert into public.session_bookings (workspace_id, session_id, member_id, state, cancelled_at)
  values (pg_temp.u(101), pg_temp.u(p_id), pg_temp.u(p_member), p_booking, case when p_booking = 'cancelled' then p_at end);
$f$;

-- Carla's: 401 anonymise, 402 the same a day later, 403 erase, 404 archive, 405 held, 406 no policy, 407 a retired
-- policy, 408 one not in force, 409 one without a period, 410 one that moved on, 414 sensitive, 415 the one that fails
do $d$ begin
  perform pg_temp.record(401, 205, 501, pg_temp.year_ago()), pg_temp.record(402, 205, 501, pg_temp.year_ago() + 1),
          pg_temp.record(403, 205, 502, pg_temp.year_ago()), pg_temp.record(404, 205, 503, pg_temp.year_ago() - 10),
          pg_temp.record(405, 205, 501, pg_temp.year_ago() - 9), pg_temp.record(406, 205, null, pg_temp.year_ago() - 900),
          pg_temp.record(407, 205, 504, pg_temp.year_ago() - 8), pg_temp.record(408, 205, 505, pg_temp.year_ago() - 7),
          pg_temp.record(409, 205, 506, pg_temp.year_ago() - 6), pg_temp.record(410, 205, 507, pg_temp.year_ago() - 5),
          pg_temp.record(414, 205, 509, pg_temp.year_ago() - 4, 'sensitive'), pg_temp.record(415, 205, 502, pg_temp.year_ago() - 3);
  perform pg_temp.note(401, 451, 1, pg_temp.year_ago()), pg_temp.note(401, 451, 2, pg_temp.year_ago());
  perform pg_temp.note(403, 453, 1, pg_temp.year_ago()), pg_temp.note(404, 454, 1, pg_temp.year_ago());
  perform pg_temp.note(405, 455, 1, pg_temp.year_ago()), pg_temp.note(415, 456, 1, pg_temp.year_ago());
end $d$;
-- the last contact: 411 Dan, with a session to come; 412 Eve, whose last kept session was a year ago and who cancelled one
-- since; 413 Fay, with a note a day short of a year ago
do $d$ begin
  perform pg_temp.record(411, 206, 508, pg_temp.year_ago() - 900), pg_temp.record(412, 207, 508, pg_temp.year_ago() - 900),
          pg_temp.record(413, 208, 508, pg_temp.year_ago() - 900);
  perform pg_temp.session(601, 206, now() + interval '3 days', 'scheduled', 'booked');
  perform pg_temp.session(602, 207, pg_temp.noon(pg_temp.year_ago()), 'completed', 'attended');
  perform pg_temp.session(603, 207, now() - interval '20 days', 'completed', 'cancelled');
  perform pg_temp.note(413, 457, 1, pg_temp.year_ago() + 1);
end $d$;
update public.retention_policies set period_months = 1 where id = pg_temp.u(507);
do $d$ begin
  perform pg_temp.record(421, 212, 511, pg_temp.year_ago(102), 'operational', 102);
  perform pg_temp.record(422, 212, 511, pg_temp.year_ago(102) + 1, 'operational', 102);
  -- one hold in place, on 405; one that was released, on 401
  perform pg_temp.run_as(2, format('select public.client_record_hold_place_v1(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(901), pg_temp.u(405), 'A claim'));
  perform pg_temp.run_as(2, format('select public.client_record_hold_place_v1(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(902), pg_temp.u(401), 'A claim'));
  perform pg_temp.run_as(2, format('select public.client_record_hold_release_v1(%L, %L, (select id from public.client_record_holds where record_id = %L), %L)::text',
    pg_temp.u(101), pg_temp.u(903), pg_temp.u(401), 'Settled'));
  update public.client_record_holds set released_at = now(), released_by_member_id = pg_temp.u(202), release_reason = 'Settled'
   where record_id = pg_temp.u(401) and released_at is null;
  perform pg_temp.run_as(5, format('select public.client_consent_record_v1(%L, %L, %L, %L, %L, %L, 0, null)::text',
    pg_temp.u(101), pg_temp.u(904), pg_temp.u(205), 'Photos', 'v1', 'given'));
  perform pg_temp.run_as(2, format('select public.client_record_assign_v1(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(905), pg_temp.u(205), pg_temp.u(204)));
  perform pg_temp.run_as(2, format('select public.client_record_read_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(401)));
end $d$;

-- ── who may ask ─────────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.run_as(n, pg_temp.preview_sql()), pg_temp.closed(), who || ' sees no preview')
  from (values (3, 'who holds the list of reads'), (4, 'a practitioner'), (5, 'the client'), (9, 'an administrator without the right'),
               (10, 'a person outside'), (11, 'the owner of another business')) x(n, who);
select is(pg_temp.run_as(n, pg_temp.run_sql(910, pg_temp.list(401))), pg_temp.closed(), who || ' disposes of nothing')
  from (values (3, 'who holds the list of reads'), (4, 'a practitioner'), (5, 'the client'), (9, 'an administrator without the right'),
               (10, 'a person outside'), (11, 'the owner of another business')) x(n, who);
select is(pg_temp.run_as(2, pg_temp.preview_sql(), true) || pg_temp.run_as(2, pg_temp.run_sql(910, pg_temp.list(401)), true),
          pg_temp.closed() || pg_temp.closed(), 'an assistant acting for the administrator neither sees nor disposes');
select is(pg_temp.run_as(11, pg_temp.preview_sql(null, 103)), pg_temp.closed(), 'with the feature off the page is closed to the owner too');

-- ── the preview ─────────────────────────────────────────────────────────────────────────────────────────────────────
create temp table seen as select pg_temp.run_as(2, pg_temp.preview_sql()) as today,
                                 pg_temp.run_as(2, pg_temp.preview_sql(pg_temp.today() + 1)) as tomorrow,
                                 pg_temp.run_as(2, pg_temp.preview_sql(pg_temp.today() + 60)) as later;
grant select on seen to authenticated;
select is((select pg_temp.words(today, 'due', 'action') from seen),
          '401 anonymise, 403 erase, 404 archive, 405 anonymise, 412 anonymise, 414 anonymise, 415 erase',
          'due today: what reached its months by the clock of its policy, each with the policy''s action; a record on its last day before is not');
select is((select pg_temp.words(tomorrow, 'due', 'action') from seen),
          '401 anonymise, 402 anonymise, 403 erase, 404 archive, 405 anonymise, 412 anonymise, 413 anonymise, 414 anonymise, 415 erase',
          'looking a day ahead, the next day''s two are due: a record of its own date, and one by its last note');
select is((select pg_temp.words(today, 'to_review', 'reason') from seen),
          '406 no_policy, 407 policy_retired, 408 policy_not_in_force, 409 no_period, 410 policy_changed',
          'apart from these, what no policy disposes of, each with the reason to look at it');
select ok((select pg_temp.row_of(later, 'due', 408) is not null and pg_temp.row_of(later, 'due', 411) is null from seen),
          'looking further ahead, a policy in force by then counts, and a client with a session to come is still not due');
select is((select pg_temp.row_of(today, 'due', 401) from seen),
          jsonb_build_object('record_id', pg_temp.u(401), 'member_id', pg_temp.u(205), 'member_name', 'Carla Example',
            'category', 'operational', 'state', 'active', 'created_at', pg_temp.noon(pg_temp.year_ago()), 'revision', 1, 'note_revisions', 2,
            'policy_id', pg_temp.u(501), 'policy_name', 'Anonymised after a year', 'policy_version', 1, 'action', 'anonymise',
            'cause', 'policy', 'due_on', (pg_temp.year_ago() + interval '12 months')::date, 'held', false),
          'a row says the record, the client, the policy with its version, the action, the day and that nothing holds it');
select is((select string_agg(pg_temp.n((x ->> 'record_id')::uuid)::text, ',') from seen, jsonb_array_elements(pg_temp.j(today) -> 'due') x
            where (x ->> 'held')::boolean), '405', 'the held record is due and says that a hold stands against it');
select is((select pg_temp.j(today) ->> 'due_total' || ',' || (pg_temp.j(today) ->> 'to_review_total') from seen), '7,5',
          'the preview counts both parts');
select unalike((select today || tomorrow || later from seen), '%Purposemark%', 'no purpose stands in a preview');
select unalike((select today || tomorrow || later from seen), '%Zqmarkednote%', 'and no note');
select is((select count(*)::int from public.client_record_reads where workspace_id = pg_temp.u(101)), 1,
          'a preview is no read of a record');
select is(pg_temp.run_as(2, pg_temp.preview_sql(pg_temp.today() - 1)), 'ERR DKO01 a preview is asked for today or a later day day',
          'a day gone by is refused');
select ok((pg_temp.today(102) <> (now() at time zone 'UTC')::date), 'the far business has another day than UTC now');
select is(pg_temp.words(pg_temp.run_as(11, pg_temp.preview_sql(null, 102)), 'due', 'due_on'),
          '421 ' || (pg_temp.year_ago(102) + interval '12 months')::date, 'there, too, today is the business''s own day: its day itself is due, the last day before is not');

-- ── a list that is none ─────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.run_as(2, pg_temp.run_sql(911, l)), 'ERR DKO01 a disposal takes 1 to 200 records of a preview, each once records', what || ' is refused')
  from (values ('null'::jsonb, 'no list'), ('{}'::jsonb, 'an object'), ('[]'::jsonb, 'an empty list'), ('["x"]'::jsonb, 'a word for a record'),
               (pg_temp.list(401) || pg_temp.list(401), 'a record named twice'),
               (jsonb_build_array(jsonb_build_object('record_id', 'x', 'revision', 1, 'note_revisions', 0, 'policy_version', 1)), 'an id that is none'),
               (jsonb_build_array(jsonb_build_object('record_id', pg_temp.u(401), 'note_revisions', 2, 'policy_version', 1)), 'a record without its revision'),
               ((select jsonb_agg(pg_temp.list(401) -> 0 || jsonb_build_object('record_id', gen_random_uuid())) from generate_series(1, 201)),
                'a list of 201')) x(l, what);

-- ── the run ─────────────────────────────────────────────────────────────────────────────────────────────────────────
-- what the preview showed, and then: 414 gets a new purpose, 415 cannot be deleted, 499 never was, 421 is another business's
create temp table shown as select pg_temp.list(401, 402, 403, 404, 405, 406, 407, 408, 409, 410, 411, 414, 415, 421)
  || jsonb_build_array(jsonb_build_object('record_id', pg_temp.u(499), 'revision', 1, 'note_revisions', 0, 'policy_version', 1)) as l;
grant select on shown to authenticated;
do $d$ begin perform pg_temp.run_as(1, format('select public.client_record_update_v1(%L, %L, %L, 1, %L)::text', pg_temp.u(101), pg_temp.u(912),
  pg_temp.u(414), '{"purpose": "Purposemark 414 again"}')); end $d$;
-- the note goes first and then the record itself fails: whatever was done of it has to come back
create function pg_temp.fails() returns trigger language plpgsql as $f$
begin
  if old.id = pg_temp.u(415) then raise exception 'Purposemark: a reason nobody is to read'; end if;
  return old;
end $f$;
create trigger aa_fails after delete on public.client_records for each row execute function pg_temp.fails();
-- every id and time of the record before it is anonymised
create temp table before as select e.value as v from public.client_records r, jsonb_each_text(to_jsonb(r)) e where r.id = pg_temp.u(401);
create temp table ran as select pg_temp.run_as(2, pg_temp.run_sql(920, (select l from shown))) as a;
select is((select pg_temp.words(a, 'done', 'outcome') from ran), '401 anonymised, 403 erased, 404 archived',
          'done: each due record by the action of its policy');
select is((select pg_temp.words(a, 'left_out', 'reason') from ran),
          '402 not_due, 405 held, 406 to_review, 407 to_review, 408 to_review, 409 to_review, 410 to_review, 411 not_due, 414 changed, 421 gone, 499 gone',
          'left out and named: what is held, changed, not due today, to review or not there; another business''s record reads as not there');
select is((select pg_temp.words(a, 'failed', 'reason') from ran), '415 failed', 'the one that failed is named, in a neutral word');
select unalike((select a from ran), '%Purposemark%', 'and the answer carries no purpose and no reason of the machine');
select is((select count(*) from public.client_records where id = pg_temp.u(415)) || ','
          || (select count(*) from public.client_record_note_revisions where record_id = pg_temp.u(415)) || ','
          || (select count(*) from public.client_record_disposals where record_id = pg_temp.u(415)), '1,1,0',
          'nothing of the failed one is half done: the record and its note are there, and no act is kept');
drop trigger aa_fails on public.client_records;

select ok(not exists (select 1 from public.client_records where id = pg_temp.u(401)), 'the anonymised record is gone');
select is((select jsonb_agg(to_jsonb(r) - public.system_column_names() - 'id') from public.client_records r where r.workspace_id = pg_temp.u(101) and r.state = 'anonymised'),
          jsonb_build_array(jsonb_build_object('workspace_id', pg_temp.u(101), 'member_id', null, 'purpose', null, 'category', 'operational',
            'retention_policy_id', pg_temp.u(501), 'retention_policy_version', 1, 'state', 'anonymised', 'author_member_id', null,
            'revision', 1, 'created_at', pg_temp.year_ago()::timestamp at time zone 'Europe/Paris', 'erase_asked_at', null)),
          'in its place stands one row: the category, the policy with its version and the day of creation, no client, purpose or author');
-- a value that is an id or a time, in the old record, the acts or the reads
insert into before select e.value from public.client_record_disposals d, jsonb_each_text(to_jsonb(d)) e where d.workspace_id = pg_temp.u(101);
insert into before select e.value from public.client_record_reads d, jsonb_each_text(to_jsonb(d)) e where d.workspace_id = pg_temp.u(101);
select is((select string_agg(e.key, ',' order by e.key) from public.client_records r, jsonb_each_text(to_jsonb(r)) e
            where r.workspace_id = pg_temp.u(101) and r.state = 'anonymised' and e.value ~ '^[0-9a-f]{4}([0-9a-f]{4})?-' and e.value in (select v from before)),
          'company_id,created_by_user,modified_by_user,retention_policy_id,workspace_id',
          'nothing of that row leads back: no id and no time of the record, the acts or the reads but the business, the policy and who disposed');
select is((select pg_temp.n(created_by_user) || ',' || pg_temp.n(modified_by_user) from public.client_records where workspace_id = pg_temp.u(101) and state = 'anonymised'), '2,2',
          'who disposed stands there, not who wrote the record');
select ok((select position(r.id::text in a) = 0 from ran, public.client_records r where r.workspace_id = pg_temp.u(101) and r.state = 'anonymised'), 'and the answer does not say which row it is');
select is((select count(*)::int from public.client_record_note_revisions where record_id in (pg_temp.u(401), pg_temp.u(403))), 0,
          'no revision of a note is kept of an anonymised or an erased record');
select is((select count(*)::int from public.client_record_holds where record_id = pg_temp.u(401)), 0,
          'nor the words of a hold that was released');
select ok(not exists (select 1 from public.client_records where id = pg_temp.u(403)), 'the erased record is gone');
select is((select state || ',' || purpose || ',' || revision || ',' || (select count(*) from public.client_record_note_revisions n where n.record_id = r.id)
             from public.client_records r where id = pg_temp.u(404)), 'archived,Purposemark 404,2,1', 'the archived one is kept whole');
select is((select count(*) from public.client_record_consents where member_id = pg_temp.u(205)) || ','
          || (select count(*) from public.client_record_reads where member_id = pg_temp.u(205)), '1,1',
          'the consents of the client and the list of who read stay');
select is((select string_agg(pg_temp.n(d.record_id) || ' ' || pg_temp.n(d.member_id) || ' ' || d.action || ' ' || d.cause || ' '
                             || pg_temp.n(d.retention_policy_id) || ' ' || d.retention_policy_version || ' ' || pg_temp.n(d.disposed_by_member_id)
                             || ' ' || pg_temp.n(d.request_id), ', ' order by d.record_id) from public.client_record_disposals d),
          '401 205 anonymise policy 501 1 202 920, 403 205 erase policy 502 1 202 920, 404 205 archive policy 503 1 202 920',
          'each act is kept: the record, the client, the action, the policy with its version, who and the request');
select is(pg_temp.j(pg_temp.run_as(2, pg_temp.run_sql(920, (select l from shown)))), (select pg_temp.j(a) || '{"replayed": true}' from ran),
          'the same request again answers the first answer');
select is((select count(*)::int from public.client_record_disposals), 3, 'and disposes of nothing more');
select matches(pg_temp.run_as(2, pg_temp.run_sql(920, pg_temp.list(402))), '^ERR DKG07', 'another list under the same request is refused');
select matches(pg_temp.run_as(1, pg_temp.run_sql(920, (select l from shown))), '^ERR DKG', 'and so is the same request by someone else');
select is(pg_temp.words(pg_temp.run_as(2, pg_temp.run_sql(921, (select l from shown))), 'left_out', 'reason'),
          '401 gone, 402 not_due, 403 gone, 404 changed, 405 held, 406 to_review, 407 to_review, 408 to_review, 409 to_review, 410 to_review, 411 not_due, 414 changed, 421 gone, 499 gone',
          'the same list in a new request finds the done ones gone or changed');
select is((select string_agg(pg_temp.n(record_id) || ' ' || action, ', ') from public.client_record_disposals where request_id = pg_temp.u(921)), '415 erase',
          'and the one that had failed goes this time');
do $d$ begin update public.workspace_role_members set role_id = pg_temp.u(302) where member_id = pg_temp.u(202); end $d$;
select is(pg_temp.run_as(2, pg_temp.run_sql(920, (select l from shown))), pg_temp.closed(), 'a right taken away refuses the answered request too');
do $d$ begin update public.workspace_role_members set role_id = pg_temp.u(301) where member_id = pg_temp.u(202); end $d$;
select is(pg_temp.words(pg_temp.run_as(2, pg_temp.preview_sql()), 'due', 'action'), '405 anonymise, 412 anonymise, 414 anonymise',
          'what is archived, anonymised or erased is not due again');
do $d$ begin perform pg_temp.note(414, 458, 1, pg_temp.today()); end $d$;
select is(pg_temp.words(pg_temp.run_as(2, pg_temp.run_sql(922, jsonb_set(pg_temp.list(414), '{0,note_revisions}', '0'))), 'left_out', 'reason'),
          '414 changed', 'a note written since the preview is a change of the record');
select is(pg_temp.words(pg_temp.run_as(2, pg_temp.run_sql(923, pg_temp.list(414, 412))), 'done', 'outcome'), '412 anonymised, 414 anonymised',
          'a sensitive record, and one by its last contact, go like the others once previewed as they are');

-- ── what no longer changes ──────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.run_as(1, format('select public.client_record_update_v1(%L, gen_random_uuid(), %L, 2, %L)::text', pg_temp.u(101), pg_temp.u(404), c)),
          'ERR DKO01 an archived record is no longer changed record_archived', 'an archived record refuses ' || what)
  from (values ('{"purpose": "x"}', 'a new purpose'), ('{"state": "active"}', 'to be opened again'), ('{"retention_policy_id": null}', 'another policy')) x(c, what);
select is(pg_temp.run_as(1, format('select public.client_record_note_write_v1(%L, gen_random_uuid(), %L, %L, %s, %L, %L)::text', pg_temp.u(101), pg_temp.u(404),
                                   pg_temp.u(note), rev, 'operational', 'x')),
          'ERR DKO01 an archived record takes no note record_archived', 'an archived record refuses ' || what)
  from (values (459, 0, 'a new note'), (454, 1, 'a correction of a note')) x(note, rev, what);
select is(pg_temp.run_as(1, format('select public.client_record_update_v1(%L, gen_random_uuid(), %L, 2, %L)::text', pg_temp.u(101), pg_temp.u(401), '{"purpose": "x"}'))
          || pg_temp.run_as(1, format('select public.client_record_note_write_v1(%L, gen_random_uuid(), %L, %L, 0, %L, %L)::text', pg_temp.u(101), pg_temp.u(401), pg_temp.u(459), 'operational', 'x'))
          || pg_temp.run_as(1, format('select public.client_record_read_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(401))),
          pg_temp.closed() || pg_temp.closed() || pg_temp.closed(), 'an anonymised record is neither read nor written by anyone');
select matches(pg_temp.run_as(2, format('select public.client_record_hold_place_v1(%L, gen_random_uuid(), %L, %L)::text', pg_temp.u(101), pg_temp.u(r), 'A claim')),
               'ERR DKX07 not a client record of the business hold_record', what || ' takes no hold')
  from (values (401, 'an anonymised record'), (403, 'an erased record')) x(r, what);
select unalike(pg_temp.run_as(2, format('select public.client_record_hold_place_v1(%L, gen_random_uuid(), %L, %L)::text', pg_temp.u(101), pg_temp.u(404), 'A claim')),
               'ERR%', 'an archived record takes a hold: that writes nothing to it');
select is(pg_temp.direct(format(s, pg_temp.u(r))), 'history_kept', 'a direct change stays refused: ' || what)
  from (values ('delete from public.client_records where id = %L', 402, 'a record deleted'),
               ('delete from public.client_record_note_revisions where record_id = %L', 405, 'a note deleted'),
               ('delete from public.client_record_holds where record_id = %L', 405, 'a hold deleted'),
               ('update public.client_records set state = ''anonymised'', purpose = null, member_id = null, author_member_id = null where id = %L', 402, 'a record anonymised'),
               ('update public.client_records set erase_asked_at = now() where id = %L', 402, 'a record marked to go'),
               ('update public.client_records set purpose = ''x'' where id = %L', 404, 'an archived record changed'),
               ('update public.client_records set category = ''sensitive'' where id = %L', 402, 'another category'),
               ('update public.client_record_disposals set action = ''erase'' where record_id = %L', 404, 'an act changed'),
               ('delete from public.client_record_disposals where record_id = %L', 404, 'an act deleted')) x(s, r, what);
do $d$ begin perform set_config('deskilo.record_disposal', pg_temp.u(402)::text, true); end $d$;
select is(pg_temp.direct(format('delete from public.client_records where id = %L', pg_temp.u(410))), 'history_kept',
          'the disposal of one record opens no other');
select is(pg_temp.direct(format('update public.client_records set state = ''anonymised'', purpose = null, member_id = null, author_member_id = null where id = %L', pg_temp.u(402))),
          'history_kept', 'and none empties a record in its place');
do $d$ begin perform set_config('deskilo.record_disposal', '', true); end $d$;
select is(coalesce(current_setting('deskilo.record_disposal', true), ''), '', 'and a run leaves nothing open behind it');

-- a policy that moved on: the record is taken over to its newer version by naming the policy again
-- the version the record 410 names after the change [p_changes] over the revision [p_revision]
create function pg_temp.version_after(p_revision int, p_changes jsonb) returns text language plpgsql as $f$
declare v text := pg_temp.run_as(1, format('select public.client_record_update_v1(%L, gen_random_uuid(), %L, %s, %L)::text', pg_temp.u(101), pg_temp.u(410), p_revision, p_changes));
begin
  return (pg_temp.j(v) ->> 'revision') || ',' || (select retention_policy_version from public.client_records where id = pg_temp.u(410));
end $f$;
select is(pg_temp.version_after(1, '{"purpose": "Purposemark kept"}'), '2,1', 'a change that does not name the policy keeps the version');
select is(pg_temp.version_after(2, jsonb_build_object('retention_policy_id', pg_temp.u(507))), '3,2',
          'naming the policy again takes the record over to its version now');
select is(pg_temp.words(pg_temp.run_as(2, pg_temp.preview_sql()), 'due', 'policy_version'), '405 1, 410 2', 'and it is due by the newer terms');

-- ── an archived record whose policy moved on or was retired ─────────────────────────────────────────────────────────
insert into public.retention_policies (id, workspace_id, name, period_months, basis, category, clock_start, end_action) values
  (pg_temp.u(523), pg_temp.u(101), 'Moves on', 120, 'Our rule', 'operational', 'record_date', 'erase');
-- person [p_who] changes the record 418, read at [p_revision]
create function pg_temp.change(p_who int, p_revision int, p_changes jsonb) returns text language sql as $f$
  select pg_temp.run_as(p_who, format('select public.client_record_update_v1(%L, gen_random_uuid(), %L, %s, %L)::text', pg_temp.u(101), pg_temp.u(418), p_revision, p_changes))
$f$;
create function pg_temp.policy(p int) returns jsonb language sql immutable as $$ select jsonb_build_object('retention_policy_id', pg_temp.u(p)) $$;
do $d$ begin perform pg_temp.record(418, 205, 523, pg_temp.year_ago() - 1); end $d$;
select is(pg_temp.change(2, 1, pg_temp.policy(502) || '{"purpose": "x"}'), pg_temp.closed(), 'whoever administers the records and may not write them changes nothing of an active one beside its policy');
do $d$ begin perform pg_temp.change(1, 1, '{"state": "archived"}'); end $d$;
update public.retention_policies set period_months = 1 where id = pg_temp.u(523);
select is(pg_temp.row_of(pg_temp.run_as(2, pg_temp.preview_sql()), 'to_review', 418) ->> 'reason', 'policy_changed', 'an archived record whose policy moved on is to review');
select is(pg_temp.change(2, 2, pg_temp.policy(523) || '{"purpose": "x"}'), pg_temp.closed(), 'its purpose is not hers to change, also beside the policy');
select is(pg_temp.change(1, 2, pg_temp.policy(523) || c), 'ERR DKO01 an archived record is no longer changed record_archived', 'nor is ' || what || ' changed by the owner beside the policy')
  from (values ('{"purpose": "x"}'::jsonb, 'the purpose'), ('{"state": "active"}', 'the state'), ('{"category": "sensitive"}', 'the category')) x(c, what);
select is(pg_temp.change(4, 2, pg_temp.policy(523)), 'ERR DKO01 an archived record is no longer changed record_archived', 'a practitioner who writes names no policy on an archived record');
select matches(pg_temp.change(2, 2, pg_temp.policy(p)), '^ERR DKX06 .* policy$', what || ' does not fit, as on an active record')
  from (values (509, 'a policy for sensitive records'), (504, 'a retired policy')) x(p, what);
select matches(pg_temp.change(2, 1, pg_temp.policy(523)), '^ERR DKO05', 'a change over an older revision is refused');
select is(pg_temp.j(pg_temp.change(2, 2, pg_temp.policy(523))) ->> 'revision', '3', 'the record administrator names the policy again');
select is((select state || ',' || purpose || ',' || retention_policy_version from public.client_records where id = pg_temp.u(418)), 'archived,Purposemark 418,2',
          'the record is as it was, under the version of now');
select is(pg_temp.row_of(pg_temp.run_as(2, pg_temp.preview_sql()), 'due', 418) ->> 'action', 'erase', 'and is judged by it: due');
update public.retention_policies set retired_at = now() where id = pg_temp.u(523);
select is(pg_temp.row_of(pg_temp.run_as(2, pg_temp.preview_sql()), 'to_review', 418) ->> 'reason', 'policy_retired', 'its policy retired, it is to review again');
select is(pg_temp.j(pg_temp.change(2, 3, pg_temp.policy(502))) ->> 'revision', '4', 'another policy is named');
select is(pg_temp.direct(format('update public.client_records set retention_policy_id = null, retention_policy_version = null, state = ''active'' where id = %L', pg_temp.u(418))),
          'history_kept', 'a direct change of more than the policy stays refused');
select is(pg_temp.words(pg_temp.run_as(2, pg_temp.run_sql(925, pg_temp.list(418))), 'done', 'outcome'), '418 erased', 'and the record goes as the policy named says');

-- ── who reads the acts ──────────────────────────────────────────────────────────────────────────────────────────────
select is((select required_permission from public.export_tables where table_name = 'client_record_disposals'), 'auditClientRecords',
          'the workbook carries the acts for whoever holds the list of reads');
select matches(pg_temp.run_as(n, 'select count(*)::text from public.client_record_disposals'), '^ERR 42501', who || ' reads no act directly')
  from (values (1, 'the owner'), (3, 'who holds the list of reads'), (5, 'the client')) x(n, who);
select is((select scope || ' ' || person_column from public.personal_export_tables where table_name = 'client_record_disposals'), 'member member_id',
          'and a person''s own export carries the acts on their records');

-- ── the books ───────────────────────────────────────────────────────────────────────────────────────────────────────
delete from public.fee_bands where workspace_id = pg_temp.u(101);
insert into public.fee_bands (workspace_id, from_pct, to_pct, fee_cents, overage_fee_cents) values (pg_temp.u(101), 0, 100, 3500, 1000);
select unalike(pg_temp.run_as(1, format('select public.create_invoice(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(205), '2026-08')), 'ERR%', 'Carla is invoiced');
do $d$ begin insert into public.retention_holds (workspace_id, doc_class, reason) values (pg_temp.u(101), 'invoice', 'An audit'); end $d$;
create temp table books as select (select jsonb_agg(to_jsonb(i) order by i.id) from public.invoices i where i.workspace_id = pg_temp.u(101)) as invoices,
  (select jsonb_agg(to_jsonb(h)) from public.retention_holds h where h.workspace_id = pg_temp.u(101)) as holds,
  (select jsonb_agg(to_jsonb(b) order by b.member_id) from public.billing_parties b where b.workspace_id = pg_temp.u(101)) as parties;
select is(pg_temp.words(pg_temp.run_as(2, pg_temp.run_sql(930, pg_temp.list(410))), 'done', 'outcome'), '410 erased',
          'a hold on the invoices keeps no record of the same client');
select is((select jsonb_agg(to_jsonb(i) order by i.id) from public.invoices i where i.workspace_id = pg_temp.u(101)), (select invoices from books),
          'and the disposal leaves the invoice as it was');
select ok((select holds from books) = (select jsonb_agg(to_jsonb(h)) from public.retention_holds h where h.workspace_id = pg_temp.u(101))
          and (select parties from books) is not distinct from (select jsonb_agg(to_jsonb(b) order by b.member_id) from public.billing_parties b where b.workspace_id = pg_temp.u(101)),
          'its hold and the billing data too');

-- ── a hold on the whole business ────────────────────────────────────────────────────────────────────────────────────
do $d$ begin
  perform pg_temp.record(416, 206, 502, pg_temp.year_ago()), pg_temp.record(417, 207, 501, pg_temp.year_ago());
  perform pg_temp.run_as(2, format('select public.client_record_hold_place_v1(%L, %L, null, %L)::text', pg_temp.u(101), pg_temp.u(940), 'An inquiry'));
end $d$;
select is(pg_temp.words(pg_temp.run_as(2, pg_temp.run_sql(941, pg_temp.list(416, 417))), 'left_out', 'reason'), '416 held, 417 held',
          'a hold on the whole business keeps every record');
do $d$ begin
  perform pg_temp.run_as(2, format('select public.client_record_hold_release_v1(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(942),
    (select id from public.client_record_holds where record_id is null and released_at is null), 'Closed'));
end $d$;
select is(pg_temp.words(pg_temp.run_as(2, pg_temp.run_sql(943, pg_temp.list(405, 416, 417))), 'left_out', 'reason'), '405 held',
          'released, the hold on one record keeps that one only');

-- ── a membership erased ─────────────────────────────────────────────────────────────────────────────────────────────
create temp table told as
select n, pg_temp.run_as(n, format('select (select x::text from jsonb_array_elements(public.preview_my_erasure(%L) -> ''retained'') x where x ->> ''store'' = ''client_records'')',
                                   pg_temp.u(101))) as said from (values (4), (5), (9)) x(n);
select is((select pg_temp.j(said) ->> 'basis' from told where n = 5), 'the business keeps what it must keep by its own duty',
          'the preview says in one sentence that the business keeps what it must keep');
select is((select count(distinct said)::int from told), 1, 'the same to everyone, whatever exists: with records and a hold, and without');
select is(pg_temp.run_as(5, format('select public.erase_my_membership(%L)::text', pg_temp.u(101))), '', 'Carla erases her membership');
select is((select string_agg(pg_temp.n(id)::text, ',' order by id) from public.client_records where member_id = pg_temp.u(205)), '404,405',
          'her records are gone, whatever their policy says, but the two that are held');
select is((select count(*)::int from public.client_record_note_revisions where member_id = pg_temp.u(205)), 2, 'the held ones keep their notes');
-- what the owner and the record administrator are refused of a held record of an erased membership
create temp table kept_as_is as select to_jsonb(r) - public.system_column_names() as r from public.client_records r where r.id in (pg_temp.u(404), pg_temp.u(405));
select is(pg_temp.run_as(who, q), 'ERR DKO01 an archived record ' || said || ' record_archived', 'a record a hold keeps after the erasure takes no ' || what)
  from (values
    (1, format('select public.client_record_note_write_v1(%L, gen_random_uuid(), %L, %L, 0, %L, %L)::text', pg_temp.u(101), pg_temp.u(405), pg_temp.u(470), 'operational', 'x'), 'takes no note', 'new note'),
    (1, format('select public.client_record_note_write_v1(%L, gen_random_uuid(), %L, %L, 1, %L, %L)::text', pg_temp.u(101), pg_temp.u(405), pg_temp.u(455), 'operational', 'x'), 'takes no note', 'correction of a note'),
    (1, format('select public.client_record_update_v1(%L, gen_random_uuid(), %L, 2, %L)::text', pg_temp.u(101), pg_temp.u(405), '{"purpose": "x"}'), 'is no longer changed', 'changed purpose'),
    (1, format('select public.client_record_update_v1(%L, gen_random_uuid(), %L, 2, %L)::text', pg_temp.u(101), pg_temp.u(405), pg_temp.policy(502)), 'is no longer changed', 'policy'),
    (2, format('select public.client_record_update_v1(%L, gen_random_uuid(), %L, 2, %L)::text', pg_temp.u(101), pg_temp.u(405), pg_temp.policy(502)), 'is no longer changed', 'policy from the record administrator'),
    (2, format('select public.client_record_update_v1(%L, gen_random_uuid(), %L, 3, %L)::text', pg_temp.u(101), pg_temp.u(404), pg_temp.policy(502)), 'is no longer changed', 'policy when it is archived too')) x(who, q, said, what);
select is(pg_temp.direct(format('update public.client_records set %s where id = %L', c, pg_temp.u(r))), 'history_kept', 'nor a direct change: ' || what)
  from (values (405, 'purpose = ''x''', 'the purpose'), (404, 'retention_policy_id = null, retention_policy_version = null', 'the policy of an archived one'),
               (405, 'erase_asked_at = null', 'the mark taken away')) x(r, c, what);
select is((select jsonb_agg(r order by r ->> 'id') from kept_as_is), (select jsonb_agg(to_jsonb(r) - public.system_column_names() order by r.id) from public.client_records r
            where r.id in (pg_temp.u(404), pg_temp.u(405))), 'both are as the erasure left them');
select is((select string_agg(distinct d.cause || ' ' || d.action || ' ' || pg_temp.n(d.disposed_by_member_id), ',') from public.client_record_disposals d
            where d.member_id = pg_temp.u(205) and d.request_id is null), 'membership_erasure erase 205', 'each act says that the membership was erased');
select ok(exists (select 1 from public.client_records where id = pg_temp.u(411)), 'another client''s record stays');
-- Sam, of whom there is no record, erases his membership; Fay leaves without erasing
do $d$ begin
  perform pg_temp.run_as(9, format('select public.erase_my_membership(%L)::text', pg_temp.u(101)));
  update public.members set status = 'exited' where id = pg_temp.u(208);
end $d$;
select is(pg_temp.run_as(1, format('select public.client_record_create_v1(%L, gen_random_uuid(), %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(m), 'x', 'operational')) like 'ERR DKN01 this page is closed to you',
          gone, 'a new record ' || what)
  from (values (205, true, 'for who has erased their membership is refused, like for nobody'), (209, true, 'is refused too where there never was one'),
               (208, false, 'for who left without erasing is written, as before'), (206, false, 'for who is there is written')) x(m, gone, what);
select is((select count(*) from public.client_record_disposals where member_id = pg_temp.u(209) and record_id is null and cause = 'membership_erasure'), 1::bigint,
          'an erasure is kept as an act of its own, also without a record');
select is(pg_temp.words(pg_temp.run_as(2, pg_temp.run_sql(950, pg_temp.list(404, 405))), 'left_out', 'reason'), '404 held, 405 held',
          'while the hold is in place no run takes them');
do $d$ begin
  perform pg_temp.run_as(2, format('select public.client_record_hold_release_v1(%L, gen_random_uuid(), %L, %L)::text', pg_temp.u(101), h.id, 'Settled'))
     from public.client_record_holds h where h.workspace_id = pg_temp.u(101) and h.released_at is null;
end $d$;
select is(pg_temp.words(pg_temp.run_as(2, pg_temp.preview_sql()), 'due', 'cause'), '404 membership_erasure, 405 membership_erasure',
          'once released they are due, the archived one too, because the membership was erased');
select is(pg_temp.words(pg_temp.run_as(2, pg_temp.run_sql(951, pg_temp.list(404, 405))), 'done', 'outcome'), '404 erased, 405 erased', 'and are erased');
select ok((select count(*) from public.client_records where workspace_id = pg_temp.u(101) and state = 'anonymised') > 0, 'what was anonymised before stays: it is nobody''s');

-- ── the business deleted ────────────────────────────────────────────────────────────────────────────────────────────
-- a business without an active owner, the only one that can be deleted
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by) values
  (pg_temp.u(104), 'Practice Closed', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(11));
insert into public.members (id, workspace_id, user_id, status, joined_at) values
  (pg_temp.u(214), pg_temp.u(104), pg_temp.u(11), 'active', '2020-01-01'), (pg_temp.u(215), pg_temp.u(104), pg_temp.u(12), 'active', '2020-01-01');
insert into public.retention_policies (id, workspace_id, name, period_months, basis, clock_start, end_action) values
  (pg_temp.u(521), pg_temp.u(104), 'Closed rule', 12, 'Our rule', 'record_date', 'anonymise');
insert into public.client_records (id, workspace_id, member_id, purpose, category, retention_policy_id, retention_policy_version, author_member_id)
select pg_temp.u(n), pg_temp.u(104), pg_temp.u(215), 'Purposemark', 'operational', pg_temp.u(521), 1, pg_temp.u(214) from generate_series(431, 432) n;
insert into public.client_record_holds (workspace_id, record_id, reason, placed_by_member_id) values (pg_temp.u(104), pg_temp.u(431), 'A claim', pg_temp.u(214));
do $d$ begin
  perform pg_temp.note(431, 461, 1, pg_temp.today());
  perform public.client_record_dispose(r, 'anonymise', 'policy', pg_temp.u(214)) from public.client_records r where r.id = pg_temp.u(432);
end $d$;
create function pg_temp.kept() returns text language sql as $f$
  select concat_ws(',', (select count(*) from public.client_records where workspace_id = pg_temp.u(104)),
                        (select count(*) from public.client_record_note_revisions where workspace_id = pg_temp.u(104)),
                        (select count(*) from public.client_record_holds where workspace_id = pg_temp.u(104)),
                        (select count(*) from public.client_record_disposals where workspace_id = pg_temp.u(104)))
$f$;
select is(pg_temp.kept(), '2,1,1,1', 'the business has a held record with a note, an anonymised one and an act');
select is(pg_temp.direct(format('delete from public.workspaces where id = %L', pg_temp.u(104))), 'done', 'the business is deleted');
select is(pg_temp.kept(), '0,0,0,0', 'with its records, the held one and the anonymised one too, their notes, holds and acts');

select * from finish();
rollback;
