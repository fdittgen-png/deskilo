-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A project's category is one of the business's service categories (1163). Projects in the shape before it carry a typed
-- text: one that is a category's label in another case and with edge spaces ('  coaching '), one no category matches
-- ('Mentoring'), one that names a retired category ('Old'), and one that names a category of another business. The rows are
-- written with no category id, as an app that has not been updated writes them; the assertions read that a matching text is
-- linked (and takes the label's spelling), every other text is kept as typed with no category, a rename of a linked category
-- rewrites the project's text, a category of another business or a retired one is refused by identity, and the create command
-- files the category the app sends. Rolled back.
begin;
select plan(10);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005010' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.project(n int) returns public.freelance_projects language sql stable as $f$
  select * from public.freelance_projects where id = pg_temp.u(n)
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'project5010@example.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Projects 5010 A', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"standaloneInvoicing": true, "serviceCategories": true}'),
  (pg_temp.u(102), 'Projects 5010 B', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"standaloneInvoicing": true, "serviceCategories": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(102), pg_temp.u(1), true, true, 'active', '2026-01-01');
insert into public.service_categories (id, workspace_id, code, label, sort_order, retired_at) values
  (pg_temp.u(301), pg_temp.u(101), 'coaching', 'Coaching', 10, null),
  (pg_temp.u(302), pg_temp.u(101), 'old', 'Old', 20, now()),
  (pg_temp.u(303), pg_temp.u(102), 'design', 'Design', 10, null);

-- ── the shape before 1163: the category is the text typed on the project ──
insert into public.freelance_projects (id, workspace_id, customer, title, category, starts)
select pg_temp.u(p), pg_temp.u(101), pg_temp.u(201), 'Project ' || p, txt, '2026-01-05'
  from (values (401, '  coaching '), (402, 'Mentoring'), (403, 'Old'), (404, 'Design')) v (p, txt);

select is((pg_temp.project(401)).category_id, pg_temp.u(301), 'a text that is an active category''s label is linked to it');
select is((pg_temp.project(401)).category, 'Coaching', 'a linked project carries the category''s label');
select ok((pg_temp.project(402)).category_id is null and (pg_temp.project(402)).category = 'Mentoring',
  'a text no category matches is kept as typed, with no category');
select ok((pg_temp.project(403)).category_id is null and (pg_temp.project(403)).category = 'Old',
  'a text that names a retired category is kept, not linked');
select ok((pg_temp.project(404)).category_id is null and (pg_temp.project(404)).category = 'Design',
  'a category of another business is never linked');

update public.service_categories set label = 'Coaching sessions' where id = pg_temp.u(301);
select is((pg_temp.project(401)).category, 'Coaching sessions', 'a rename of the category rewrites the project''s text');

select throws_ok(
  $$update public.freelance_projects set category_id = '00000000-0000-4000-8000-000050100303' where id = '00000000-0000-4000-8000-000050100402'$$,
  'DKX04', 'service_category_unknown', 'a category of another business is refused by identity');
select throws_ok(
  $$update public.freelance_projects set category_id = '00000000-0000-4000-8000-000050100302' where id = '00000000-0000-4000-8000-000050100402'$$,
  'DKX04', 'service_category_unknown', 'a retired category is refused by identity');

-- ── the create command files the category the app sends ──
do $$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);
  perform public.project_work_v1(pg_temp.u(101), 'create', jsonb_build_object(
    'id', pg_temp.u(405), 'title', 'Created', 'category', 'Coaching sessions', 'category_id', pg_temp.u(301),
    'customer', pg_temp.u(201), 'starts', '2026-02-01'));
  perform public.project_work_v1(pg_temp.u(101), 'create', jsonb_build_object(
    'id', pg_temp.u(406), 'title', 'Typed', 'category', 'Freelance', 'customer', pg_temp.u(201), 'starts', '2026-02-01'));
end
$$;
select ok((pg_temp.project(405)).category_id = pg_temp.u(301) and (pg_temp.project(405)).category = 'Coaching sessions',
  'create files the category id the app sends');
select ok((pg_temp.project(406)).category_id is null and (pg_temp.project(406)).category = 'Freelance',
  'create from an app that sends only a text keeps a text no category matches');

select * from finish();
rollback;
