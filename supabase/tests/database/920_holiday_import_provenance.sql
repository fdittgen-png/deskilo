-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- #5119 — an imported holiday keeps its source, year and region, and a
-- re-import previews what the source changed before anything is written.
--
-- Two regions of one source and year (DE-BY, DE-BW), a day of the
-- workspace's own, an invoiced month, a re-import twice, a day the source
-- renamed and a day it dropped. Only the owner's kept days are written;
-- a day of the workspace's own and a day of another region are never
-- touched; a dropped day is named and kept.
begin;
select plan(22);

do $seed$
declare
  u_owner uuid := '00000000-0000-4000-8000-000000005119';
  u_member uuid := '00000000-0000-4000-8000-00000000511a';
  ws uuid; m_owner uuid;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password,
                          email_confirmed_at, created_at, updated_at)
  values (u_owner, '00000000-0000-0000-0000-000000000000', 'authenticated',
          'authenticated', 'reimport-owner@deskilo.test', '', now(), now(), now()),
         (u_member, '00000000-0000-0000-0000-000000000000', 'authenticated',
          'authenticated', 'reimport-member@deskilo.test', '', now(), now(), now());

  insert into public.workspaces (name, country_code, currency_code, timezone, created_by)
  values ('Reimport', 'DE', 'EUR', 'Europe/Berlin', u_owner) returning id into ws;
  update public.workspaces
     set feature_flags = coalesce(feature_flags, '{}'::jsonb)
                         || '{"publicHolidays": true, "holidayImport": true}'
   where id = ws;
  insert into public.members (workspace_id, user_id, is_owner, is_admin)
  values (ws, u_owner, true, true) returning id into m_owner;
  insert into public.members (workspace_id, user_id, is_owner, is_admin)
  values (ws, u_member, false, false);

  insert into public.invoices (workspace_id, member_id, issuer_member_id, number,
                               title, lines, total_cents, currency, member_name,
                               workspace_name, issuer_name, signature, period)
  values (ws, m_owner, m_owner, 'REI-1', 'June', '[]'::jsonb, 5000, 'EUR',
          'Owner', 'Reimport', 'Owner', 'sig', '2026-06');
  -- The workspace's own day: the space closes on Christmas Eve.
  insert into public.closure_days (workspace_id, day, reason)
  values (ws, date '2026-12-24', 'Our own Christmas Eve');

  perform set_config('deskilo.rei.ws', ws::text, false);
  perform set_config('deskilo.rei.owner', u_owner::text, false);
  perform set_config('deskilo.rei.member', u_member::text, false);
end
$seed$;

create or replace function pg_temp.act_as(p_who text) returns void language plpgsql as $act$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', current_setting('deskilo.rei.' || p_who),
                      'role', 'authenticated')::text, true);
end
$act$;

create or replace function pg_temp.call(p_days jsonb, p_region text, p_apply boolean)
returns jsonb language sql as $$
  select public.import_closure_days_v2(
    current_setting('deskilo.rei.ws')::uuid, p_days,
    jsonb_build_object('source', 'Nager.Date (date.nager.at)', 'year', 2026,
                       'region', p_region, 'coverage', '2026-10-01'),
    p_apply);
$$;

create or replace function pg_temp.origin(p_answer jsonb, p_day text) returns text
language sql as $$
  select d ->> 'origin' from jsonb_array_elements(p_answer -> 'days') d
   where d ->> 'day' = p_day;
$$;

create or replace function pg_temp.row_of(p_day date) returns public.closure_days
language sql as $$
  select c from public.closure_days c
   where c.workspace_id = current_setting('deskilo.rei.ws')::uuid and c.day = p_day;
$$;

grant execute on all functions in schema pg_temp to authenticated, anon;

-- Bavaria, first import: New Year twice under two names, Epiphany (DE-BY),
-- Corpus Christi in the invoiced June, Christmas Eve already the
-- workspace's own, Labour Day left open by the owner.
create or replace function pg_temp.bavaria() returns jsonb language sql as $$
  select '[{"day": "2026-01-01", "name": "Neujahr"},
           {"day": "2026-01-01", "name": "Neujahrstag"},
           {"day": "2026-01-06", "name": "Heilige Drei Könige"},
           {"day": "2026-05-01", "name": "Tag der Arbeit", "keep": false},
           {"day": "2026-06-04", "name": "Fronleichnam"},
           {"day": "2026-12-24", "name": "Heiligabend"}]'::jsonb;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- --------------------------------------------------------------- gates
select pg_temp.act_as('member');
select throws_matching($$ select pg_temp.call(pg_temp.bavaria(), 'DE-BY', false) $$,
  'only an owner', 'a member may not import closure days');

select pg_temp.act_as('owner');
select throws_matching(
  format($$ select public.import_closure_days_v2(%L, '[]'::jsonb, '{"year": 2026}'::jsonb) $$,
         current_setting('deskilo.rei.ws')),
  'must name its source', 'an import without its source is refused');
select throws_matching(
  $$ select pg_temp.call('[{"day": "2027-01-01", "name": "Neujahr"}]'::jsonb, 'DE-BY', false) $$,
  'source year', 'a day outside the source year is refused');

-- --------------------------------------------------- the first preview
select is(pg_temp.origin(pg_temp.call(pg_temp.bavaria(), 'DE-BY', false), '2026-01-06'),
  'new', 'a day not yet in the calendar is new');
select is(pg_temp.origin(pg_temp.call(pg_temp.bavaria(), 'DE-BY', false), '2026-12-24'),
  'local', 'the workspace''s own day is named as its own');
select is(jsonb_array_length(pg_temp.call(pg_temp.bavaria(), 'DE-BY', false) -> 'duplicates'), 1,
  'the second name on one date is named as a duplicate');
select is(pg_temp.call(pg_temp.bavaria(), 'DE-BY', false) -> 'last_refreshed_at', 'null'::jsonb,
  'a scope never imported has no last refresh');

-- ----------------------------------------------------- the first apply
select is((pg_temp.call(pg_temp.bavaria(), 'DE-BY', true) ->> 'created')::int, 2,
  'New Year and Epiphany are created: Labour Day unticked, June invoiced, Christmas Eve the workspace''s own');
select is((pg_temp.row_of(date '2026-01-06')).source_region, 'DE-BY',
  'the imported day keeps its region');
select is((pg_temp.row_of(date '2026-01-06')).source_year, 2026,
  'the imported day keeps its source year');
select is((pg_temp.row_of(date '2026-01-01')).reason, 'Neujahr',
  'the first name sent on a date is the one written');
select ok((pg_temp.row_of(date '2026-01-06')).refreshed_at is not null,
  'the imported day keeps its last successful refresh');
select is((pg_temp.row_of(date '2026-12-24')).reason, 'Our own Christmas Eve',
  'the workspace''s own day is not overwritten');
select is((pg_temp.row_of(date '2026-05-01')).id, null,
  'the day left open is not written');

-- ---------------------------------- re-import: renamed and dropped days
-- The source renamed Epiphany and no longer lists New Year.
create or replace function pg_temp.bavaria_again() returns jsonb language sql as $$
  select '[{"day": "2026-01-06", "name": "Erscheinung des Herrn"},
           {"day": "2026-05-01", "name": "Tag der Arbeit", "keep": false},
           {"day": "2026-12-24", "name": "Heiligabend"}]'::jsonb;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

select is(pg_temp.origin(pg_temp.call(pg_temp.bavaria_again(), 'DE-BY', false), '2026-01-06'),
  'changed', 'a day the source renamed is named as changed');
select is(pg_temp.call(pg_temp.bavaria_again(), 'DE-BY', false) -> 'removed',
  '[{"day": "2026-01-01", "key": "Neujahr"}]'::jsonb,
  'a day the source no longer lists is named');
select ok(pg_temp.call(pg_temp.bavaria_again(), 'DE-BY', false) -> 'last_refreshed_at' <> 'null'::jsonb,
  'a scope imported before names its last refresh');
select is((pg_temp.call(pg_temp.bavaria_again(), 'DE-BY', true) ->> 'updated')::int, 1,
  'the renamed day the owner kept takes the new name');
select is((pg_temp.row_of(date '2026-01-01')).reason, 'Neujahr',
  'a day the source dropped is kept, never deleted');

-- The second re-import of the same list changes nothing.
select is(pg_temp.call(pg_temp.bavaria_again(), 'DE-BY', true) - 'days' - 'removed'
          - 'duplicates' - 'last_refreshed_at' - 'locked_months',
  '{"created": 0, "updated": 0}'::jsonb,
  'importing the same list twice creates and renames nothing');

-- ------------------------------------------- another region of the year
select is(pg_temp.origin(pg_temp.call(
    '[{"day": "2026-01-06", "name": "Heilige Drei Könige"}]'::jsonb, 'DE-BW', false),
    '2026-01-06'),
  'other', 'a day imported for another region is named as such');
select is((pg_temp.call('[{"day": "2026-01-06", "name": "Heilige Drei Könige"}]'::jsonb,
                        'DE-BW', true) ->> 'updated')::int, 0,
  'a day of another region is never renamed');

select * from finish();
rollback;
