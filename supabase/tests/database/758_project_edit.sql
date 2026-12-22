-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A project is changed on the form it was created with (1165): project_work_v1's 'update' files the name, customer,
-- category, dates, hours and budget under the same rules as the create. The assertions read a change that is filed, a kept
-- text that names no category staying as typed when no category is picked, and the refusals: a category of another
-- business, a project of another business, a member without the right to issue invoices, and a period that would leave
-- entries outside it, which names how many. A refused change leaves the project as it was. An event that is no longer there
-- when it is turned into time is refused as changed. Rolled back.
begin;
select plan(11);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005011' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.project(n int) returns public.freelance_projects language sql stable as $f$
  select * from public.freelance_projects where id = pg_temp.u(n)
$f$;
create function pg_temp.act_as(n int) returns void language sql as $f$
  select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
$f$;
create function pg_temp.edit(w int, p int, category_id int, category text, ends text default '2026-06-30')
returns jsonb language sql as $f$
  select public.project_work_v1(pg_temp.u(w), 'update', jsonb_build_object(
    'id', pg_temp.u(p), 'title', 'Renamed', 'category', category,
    'category_id', case when category_id is null then null else pg_temp.u(category_id) end,
    'customer', pg_temp.u(201), 'starts', '2026-02-01', 'ends', ends, 'hours', 40, 'budget', '1500.50'))
$f$;
create function pg_temp.refusal_detail(q text) returns jsonb language plpgsql as $f$
declare d text;
begin
  execute q;
  return null;
exception when sqlstate 'DKG11' then
  get stacked diagnostics d = pg_exception_detail;
  return d::jsonb;
end
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at) values
  (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'project5011@example.test', '', now(), now(), now()),
  (pg_temp.u(2), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'member5011@example.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Projects 5011 A', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"standaloneInvoicing": true, "serviceCategories": true}'),
  (pg_temp.u(102), 'Projects 5011 B', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"standaloneInvoicing": true, "serviceCategories": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(102), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01');
insert into public.service_categories (id, workspace_id, code, label, sort_order, retired_at) values
  (pg_temp.u(301), pg_temp.u(101), 'coaching', 'Coaching', 10, null),
  (pg_temp.u(302), pg_temp.u(101), 'design', 'Design', 20, null),
  (pg_temp.u(303), pg_temp.u(102), 'audit', 'Audit', 10, null);
insert into public.freelance_projects (id, workspace_id, customer, title, category, category_id, starts) values
  (pg_temp.u(401), pg_temp.u(101), pg_temp.u(201), 'Linked', 'Coaching', pg_temp.u(301), '2026-01-05'),
  (pg_temp.u(402), pg_temp.u(101), pg_temp.u(201), 'Typed', 'Mentoring', null, '2026-01-05'),
  (pg_temp.u(403), pg_temp.u(102), pg_temp.u(202), 'Elsewhere', 'Audit', pg_temp.u(303), '2026-01-05');
insert into public.project_entries (id, workspace_id, project, kind, label, day, minutes, sell) values
  (pg_temp.u(501), pg_temp.u(101), pg_temp.u(401), 'Time', 'Work', '2026-03-10', 60, 50),
  (pg_temp.u(502), pg_temp.u(101), pg_temp.u(401), 'Time', 'Review', '2026-04-02', 30, 25);

-- ── a change is filed: name, category by identity, dates, hours and budget ──
do $$ begin perform pg_temp.act_as(1); perform pg_temp.edit(101, 401, 302, 'Design'); end $$;
select ok((pg_temp.project(401)).title = 'Renamed' and (pg_temp.project(401)).category_id = pg_temp.u(302)
  and (pg_temp.project(401)).category = 'Design', 'update files the name and the category the app sends');
select ok((pg_temp.project(401)).starts = '2026-02-01' and (pg_temp.project(401)).ends = '2026-06-30'
  and (pg_temp.project(401)).hours = 40 and (pg_temp.project(401)).budget = 1500.50, 'update files the dates, hours and budget');

-- ── a kept text that names no category stays as typed when no category is picked ──
do $$ begin perform pg_temp.edit(101, 402, null, 'Mentoring'); end $$;
select ok((pg_temp.project(402)).title = 'Renamed' and (pg_temp.project(402)).category_id is null
  and (pg_temp.project(402)).category = 'Mentoring', 'a project saved without a pick keeps its text, with no category');

-- ── refusals ──
select throws_ok($$select pg_temp.edit(101, 402, 303, 'Audit')$$,
  'DKX04', 'service_category_unknown', 'a category of another business is refused by identity');
select throws_ok($$select pg_temp.edit(101, 403, 301, 'Coaching')$$,
  'DKG11', 'unknown project', 'a project of another business is not found');
select ok((pg_temp.project(403)).title = 'Elsewhere', 'the project of another business is unchanged');
select throws_ok($$select pg_temp.edit(101, 401, 301, 'Coaching', '2026-02-28')$$,
  'DKG11', 'entries lie outside the project dates', 'a period that leaves entries outside it is refused');
select is(pg_temp.refusal_detail($$select pg_temp.edit(101, 401, 301, 'Coaching', '2026-02-28')$$),
  '{"field": "day", "reason": "outside_project", "entries": 2}'::jsonb, 'the refusal names how many entries fall outside');
do $$ begin perform pg_temp.act_as(2); end $$;
select throws_ok($$select pg_temp.edit(101, 401, 301, 'Coaching')$$,
  'P0001', 'admins may not issue invoices here', 'a member without the right to issue invoices may not change a project');
do $$ begin perform pg_temp.act_as(1); end $$;
select ok((pg_temp.project(401)).ends = '2026-06-30' and (pg_temp.project(401)).category_id = pg_temp.u(302),
  'a refused change leaves the project as it was');

-- ── an event turned into time ──
select throws_ok(format($$select public.project_work_v1(%L, 'convert', jsonb_build_object('project', %L, 'id', %L,
  'kind', 'Time', 'label', 'Talk', 'day', '2026-03-11', 'minutes', 60, 'sell', 50))$$,
  pg_temp.u(101), pg_temp.u(401), pg_temp.u(501)),
  'DK409', 'the event changed', 'an event that is no longer there is refused as changed, and nothing is filed for it');

select * from finish();
rollback;
