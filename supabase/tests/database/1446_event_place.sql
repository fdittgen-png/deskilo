-- SPDX-License-Identifier: AGPL-3.0-or-later
-- An event of a project says where it takes place: kept as typed, refused on any other kind, and read by whoever sees the event.
begin;
select plan(21);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00014461' || lpad(n::text, 4, '0'))::uuid;
$$;
-- what the operation answers person n, or the code and the detail (without one, the sentence) of its refusal
create function pg_temp.got(n int, op text, data jsonb default '{}') returns text language plpgsql as $f$
declare
  sentence text;
  detail text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  return public.project_work_v1(pg_temp.u(101), op, data)::text;
exception when others then
  get stacked diagnostics sentence = message_text, detail = pg_exception_detail;
  return sqlstate || ' ' || coalesce(nullif(detail, ''), sentence);
end
$f$;
-- an hour on project 401 as an app sends it, with what the case adds or changes
create function pg_temp.entry(n int, more jsonb default '{}') returns jsonb language sql stable as $f$
  select jsonb_build_object('id', pg_temp.u(n), 'project', pg_temp.u(401), 'kind', 'Event', 'label', 'Site meeting', 'day', '2026-03-12', 'minutes', 60) || more
$f$;
-- the entry as it stands: its kind, its name and its place
create function pg_temp.stands(n int) returns text language sql volatile as $f$
  select coalesce((select concat_ws(' | ', kind, label, coalesce(place, '-')) from public.project_entries where id = pg_temp.u(n)), 'gone')
$f$;
-- the place of event n in an answer that lists entries under the given name
create function pg_temp.read_place(answer text, list text, n int) returns text language sql immutable as $f$
  select coalesce((select x ->> 'place' from jsonb_array_elements(answer::jsonb -> list) x where x ->> 'id' = pg_temp.u(n)::text), '-')
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'place1446-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Place 1446', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"standaloneInvoicing": true, "purchases": true, "projectTime": true}',
   '{"member": ["recordProjectTime"]}');
-- 201 the owner, 202 on the team of project 401, 203 on no team, 210 a customer
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
  (pg_temp.u(210), pg_temp.u(101), null, false, false, 'customer', '2026-01-01');
insert into public.freelance_projects (id, workspace_id, customer, title, starts, ends) values
  (pg_temp.u(401), pg_temp.u(101), pg_temp.u(210), 'House extension', '2026-01-05', '2099-12-31');
insert into public.project_entries (id, workspace_id, project, kind, label, worker, day, minutes, sell) values
  (pg_temp.u(301), pg_temp.u(101), pg_temp.u(401), 'Partner', 'Carpenter', pg_temp.u(202), '2026-01-05', 60, 80);

-- ── kept ──
select is(pg_temp.got(1, 'add', pg_temp.entry(501, jsonb_build_object('place', '  Cellar of the domaine ', 'worker', pg_temp.u(202)))), '{}', 'an event with a place is filed');
select is(pg_temp.stands(501), 'Event | Site meeting | Cellar of the domaine', 'its place stands without the blanks around it');
select is(pg_temp.got(1, 'add', pg_temp.entry(502)), '{}', 'an app of the last release files an event without the key');
select is(pg_temp.stands(502), 'Event | Site meeting | -', 'and it has no place');
select is(pg_temp.got(1, 'add', pg_temp.entry(503, '{"place": "   "}')), '{}', 'blanks alone are no place');
select is(pg_temp.stands(503), 'Event | Site meeting | -', 'and none is kept');
select is(pg_temp.got(1, 'add', pg_temp.entry(504, jsonb_build_object('place', repeat('x', 120)))), '{}', 'a place of 120 characters is filed');

-- ── refused ──
select is(pg_temp.got(1, 'add', pg_temp.entry(505, jsonb_build_object('place', repeat('x', 121)))), 'DKG11 {"field": "place", "reason": "too_long"}', 'a longer one is refused by name');
select is(pg_temp.stands(505), 'gone', 'and nothing of it is filed');
select is(pg_temp.got(1, 'add', pg_temp.entry(506, '{"kind": "Time", "sell": "80", "place": "Cellar"}')), 'DKG11 {"field": "place", "reason": "unexpected"}', 'time has no place');
select is(pg_temp.got(1, 'add', pg_temp.entry(507, '{"kind": "Sale", "sell": "80", "place": "Cellar"}')), 'DKG11 {"field": "place", "reason": "unexpected"}', 'nor has a sale');
select is(pg_temp.got(1, 'add', pg_temp.entry(505, '{"place": "Cellar"}')), '{}', 'put right, the refused event is filed');
select throws_ok($$ update public.project_entries set place = 'Cellar' where id = pg_temp.u(301) $$, '23514', null, 'the table itself keeps a place off every other kind');

-- ── read ──
select is(pg_temp.read_place(pg_temp.got(1, 'list'), 'entries', 501), 'Cellar of the domaine', 'the book carries it');
select is(pg_temp.read_place(pg_temp.got(1, 'entries', jsonb_build_object('project', pg_temp.u(401))), 'entries', 501), 'Cellar of the domaine', 'the entries of the project carry it');
select is(pg_temp.read_place(pg_temp.got(2, 'mine'), 'events', 501), 'Cellar of the domaine', 'the member it is given to reads it');
select is(pg_temp.read_place(pg_temp.got(2, 'mine'), 'events', 505), '-', 'and not that of an event that is not theirs');
select ok(pg_temp.got(3, 'mine') not like '%Cellar%', 'a member on no team reads none');

-- ── an app that does not know it ──
select is(pg_temp.got(1, 'done', jsonb_build_object('id', pg_temp.u(501), 'project', pg_temp.u(401), 'done', true)) not like '%place%' and pg_temp.stands(501) = 'Event | Site meeting | Cellar of the domaine', true,
  'another action on the event, without the key, leaves the place as it stands');
select is(pg_temp.got(1, 'convert', pg_temp.entry(501, '{"kind": "Time", "sell": "80", "label": "Site meeting, Cellar of the domaine"}')), '{}', 'the event becomes time');
select is(pg_temp.stands(501), 'Time | Site meeting, Cellar of the domaine | -', 'whose note says where it was, and which has no place of its own');

select * from finish();
rollback;
