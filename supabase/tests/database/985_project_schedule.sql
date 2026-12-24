-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The schedule of a project: a task is filed with what it waits for and read back as it was sent; the same new task
-- sent twice is one; a change names the revision it was made on and another's change meanwhile is refused as changed; tasks
-- never wait for each other in a round, whether two or three close it; a link somebody else made while a task was open in
-- a form stays, and closes the circle as any other does, and one somebody else took out meanwhile stays out; a removed task takes its links along, and is filed
-- again with them; a promised day belongs to a milestone only; and nobody reads or changes a schedule without the right to
-- issue invoices, in another business or while the feature is off. Rolled back.
begin;
select plan(27);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00009750' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.act_as(n int) returns void language sql as $f$
  select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
$f$;
create function pg_temp.door(op text, data jsonb, w int default 101, p int default 401) returns jsonb language sql as $f$
  select public.project_schedule_v1(pg_temp.u(w), op, jsonb_build_object('project', pg_temp.u(p)) || data)
$f$;
-- the links [pairs], each written '1>2', as the door takes them
create function pg_temp.wire(variadic pairs text[]) returns jsonb language sql as $f$
  select coalesce(jsonb_agg(jsonb_build_object('from', pg_temp.u(split_part(x, '>', 1)::int),
    'to', pg_temp.u(split_part(x, '>', 2)::int))), '[]') from unnest(pairs) x
$f$;
-- files task [n] of [days] days that waits for [after]; [seen] is the revision it was read with
create function pg_temp.put(n int, days int, after int[] default '{}', seen int default null, more jsonb default '{}')
returns jsonb language sql as $f$
  select pg_temp.door('put', jsonb_build_object('id', pg_temp.u(n), 'title', 'Task ' || n, 'days', days, 'revision', seen,
    'links', (select coalesce(jsonb_agg(jsonb_build_object('from', pg_temp.u(a), 'to', pg_temp.u(n))), '[]') from unnest(after) a)) || more)
$f$;
create function pg_temp.tasks() returns jsonb language sql as $f$ select pg_temp.door('read', '{}')->'tasks' $f$;
create function pg_temp.links() returns text language sql as $f$
  select coalesce(string_agg(right(l->>'from', 1) || '>' || right(l->>'to', 1), ' ' order by l->>'from', l->>'to'), '')
    from jsonb_array_elements(pg_temp.door('read', '{}')->'links') l
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at) values
  (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'project975@example.test', '', now(), now(), now()),
  (pg_temp.u(2), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'member975@example.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Schedule A', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"standaloneInvoicing": true, "projectSchedule": true}'),
  (pg_temp.u(102), 'Schedule B', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"standaloneInvoicing": true, "projectSchedule": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(102), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01');
insert into public.freelance_projects (id, workspace_id, customer, title, category, starts, ends) values
  (pg_temp.u(401), pg_temp.u(101), pg_temp.u(201), 'Shop', 'Design', '2026-02-02', '2026-03-13'),
  (pg_temp.u(402), pg_temp.u(102), pg_temp.u(202), 'Elsewhere', 'Design', '2026-02-02', null);

-- ── a task is filed and read back ──
do $$ begin perform pg_temp.act_as(1); end $$;
select is(pg_temp.door('read', '{}') - 'tasks' - 'links',
  '{"title": "Shop", "starts": "2026-02-02", "ends": "2026-03-13"}'::jsonb, 'a schedule carries the dates of its project');
select is(pg_temp.put(1, 3, more => '{"phase": " Works ", "not_before": "2026-02-04"}'), '{"revision": 1}'::jsonb,
  'a new task is filed');
select is(pg_temp.tasks()->0,
  jsonb_build_object('id', pg_temp.u(1), 'title', 'Task 1', 'phase', 'Works', 'days', 3, 'not_before', '2026-02-04',
    'promised', null, 'done_from', null, 'done_to', null, 'revision', 1), 'and read back as it was sent');
select is(pg_temp.put(1, 3, more => '{"phase": " Works ", "not_before": "2026-02-04"}'), '{"revision": 1}'::jsonb,
  'the same new task sent again is that one');
select is(jsonb_array_length(pg_temp.tasks()), 1, 'and none beside it');

-- ── what waits for what ──
do $$ begin perform pg_temp.put(2, 2, '{1}'); perform pg_temp.put(3, 0, '{1,2}', more => '{"promised": "2026-03-06"}'); end $$;
select is(pg_temp.links(), '1>2 1>3 2>3', 'a task is filed with what it waits for');
select is(pg_temp.put(3, 0, '{2}', seen => 1, more => jsonb_build_object('links_before', pg_temp.wire('1>3', '2>3'))), '{"revision": 2}'::jsonb, 'a change is filed on the revision it was read with');
select is(pg_temp.links(), '1>2 2>3', 'a link it was read with and is not sent again goes, the other stays');
select throws_ok($$select pg_temp.put(3, 0, '{1}', seen => 1)$$, 'DK409', 'the task changed',
  'a change made on an earlier state is refused');
select is(pg_temp.links(), '1>2 2>3', 'and changes nothing');

-- ── never in a round ──
select throws_ok($$select pg_temp.put(2, 2, seen => 1, more => jsonb_build_object('links', jsonb_build_array(
    jsonb_build_object('from', pg_temp.u(1), 'to', pg_temp.u(2)), jsonb_build_object('from', pg_temp.u(2), 'to', pg_temp.u(1)))))$$,
  'DKG11', 'the tasks would wait for each other', 'two tasks never wait for each other');
select throws_ok($$select pg_temp.put(1, 3, '{3}', seen => 1, more => jsonb_build_object('links', jsonb_build_array(
    jsonb_build_object('from', pg_temp.u(3), 'to', pg_temp.u(1)), jsonb_build_object('from', pg_temp.u(1), 'to', pg_temp.u(2)))))$$,
  'DKG11', 'the tasks would wait for each other', 'nor do three in a round');
select throws_ok($$select pg_temp.put(1, 3, '{1}', seen => 1)$$, '23514', null, 'nor does a task wait for itself');

-- ── out, and back ──
select is(pg_temp.door('remove', jsonb_build_object('id', pg_temp.u(2), 'revision', 1)), '{}'::jsonb, 'a task is taken out');
select is(pg_temp.links(), '', 'with every link it had');
do $$ begin perform pg_temp.put(2, 2, more => jsonb_build_object('links', jsonb_build_array(
    jsonb_build_object('from', pg_temp.u(1), 'to', pg_temp.u(2)), jsonb_build_object('from', pg_temp.u(2), 'to', pg_temp.u(3))))); end $$;
select is(pg_temp.links(), '1>2 2>3', 'and filed again with them, those to it and those from it');

-- ── two people at once: task 2 was open in a form, with 1>2 and 2>3, when somebody else made 5 wait for it ──
do $$ begin perform pg_temp.put(5, 1); perform pg_temp.put(5, 1, '{2}', seen => 1); end $$;
select throws_ok($$select pg_temp.put(2, 4, seen => 1, more => jsonb_build_object(
    'links_before', pg_temp.wire('1>2', '2>3'), 'links', pg_temp.wire('1>2', '2>3', '5>2')))$$,
  'DKG11', 'the tasks would wait for each other', 'a circle over a link the form did not know is refused');
select is(pg_temp.put(2, 4, seen => 1, more => jsonb_build_object(
    'links_before', pg_temp.wire('1>2', '2>3'), 'links', pg_temp.wire('1>2', '2>3'))), '{"revision": 2}'::jsonb,
  'the form is saved');
select is(pg_temp.links(), '1>2 2>3 2>5', 'and the link somebody else made meanwhile is still there');
do $$ begin perform pg_temp.put(2, 4, seen => 2, more => jsonb_build_object('links_before', pg_temp.wire('1>2', '2>3', '2>5'),
    'links', (select jsonb_agg(l || '{"lag": 2}') from jsonb_array_elements(pg_temp.wire('1>2', '2>5')) l))); end $$;
select is((select jsonb_agg(l->'lag') from jsonb_array_elements(pg_temp.door('read', '{}')->'links') l), '[2, 2]'::jsonb,
  'a link that stays takes the days it is sent with, and one taken out is gone');

-- ── two people at once: task 2 was open in a form, with 1>2 and 2>5, when somebody else took 1>2 out ──
do $$ begin perform pg_temp.put(1, 3, seen => 1, more => jsonb_build_object('links_before', pg_temp.wire('1>2'))); end $$;
select is(pg_temp.links(), '2>5', 'a task is made to wait no longer from the side of what it waited for');
select is(pg_temp.put(2, 4, seen => 3, more => (select jsonb_build_object('title', 'Another name', 'links_before', l, 'links', l)
    from (select jsonb_agg(x || '{"lag": 2}') l from jsonb_array_elements(pg_temp.wire('1>2', '2>5')) x) read)),
  '{"revision": 4}'::jsonb, 'the form is saved with another title');
select is(pg_temp.links() || ' ' || (select x->>'title' from jsonb_array_elements(pg_temp.tasks()) x where x->>'id' = pg_temp.u(2)::text),
  '2>5 Another name', 'the title is changed, and the link somebody else took out stays out');

-- ── who, where and when not ──
select throws_ok($$select pg_temp.put(4, 2, more => '{"promised": "2026-03-06"}')$$, '23514', null,
  'only a milestone is promised for a day');
select throws_ok($$select pg_temp.door('read', '{}', 102, 401)$$, 'DKG11', 'unknown project', 'a project of another business is not found');
do $$ begin perform pg_temp.act_as(2); end $$;
select throws_ok($$select pg_temp.tasks()$$, 'DKN01', null, 'a member without the right to issue invoices does not read it');
do $$ begin perform pg_temp.act_as(1);
  update public.workspaces set feature_flags = feature_flags || '{"projectSchedule": false}' where id = pg_temp.u(101); end $$;
select throws_ok($$select pg_temp.tasks()$$, 'DKN01', 'the feature is off', 'nothing is read while the feature is off');

select * from finish();
rollback;
