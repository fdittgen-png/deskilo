-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A project is invoiced in one draft (1168): project_work_v1's 'invoice' puts every open time and sale of the project
-- into one standalone invoice draft, the time as its hours at the hourly net and each sale as one piece, named after the
-- project, the time first; a partner's time also makes its supplier bill. A scheduled event stays out and open. Each billed entry names the draft, so a second
-- invoice holds only what was added since, and nothing open is refused. A member without the right to issue invoices
-- and a project of another business are refused. Rolled back.
begin;
select plan(14);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005012' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.act_as(n int) returns void language sql as $f$
  select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
$f$;
create function pg_temp.invoice(w int, p int) returns jsonb language sql as $f$
  select public.project_work_v1(pg_temp.u(w), 'invoice', jsonb_build_object('project', pg_temp.u(p)))
$f$;
create function pg_temp.entry(n int) returns public.project_entries language sql stable as $f$
  select * from public.project_entries where id = pg_temp.u(n)
$f$;
create temporary table drafts (n int primary key, answer jsonb);

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at) values
  (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'project5012@example.test', '', now(), now(), now()),
  (pg_temp.u(2), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'member5012@example.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Projects 5012 A', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"standaloneInvoicing": true, "purchases": true}'),
  (pg_temp.u(102), 'Projects 5012 B', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"standaloneInvoicing": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(102), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01');
insert into public.freelance_projects (id, workspace_id, customer, title, category, starts) values
  (pg_temp.u(401), pg_temp.u(101), pg_temp.u(201), 'Website', 'Design', '2026-01-05'),
  (pg_temp.u(403), pg_temp.u(102), pg_temp.u(202), 'Elsewhere', 'Audit', '2026-01-05');
insert into public.project_entries (id, workspace_id, project, kind, label, day, at_time, minutes, sell) values
  (pg_temp.u(501), pg_temp.u(101), pg_temp.u(401), 'Sale', 'Hosting', '2026-03-01', null, 1, 120),
  (pg_temp.u(502), pg_temp.u(101), pg_temp.u(401), 'Time', 'Draft', '2026-03-10', null, 90, 80),
  (pg_temp.u(503), pg_temp.u(101), pg_temp.u(401), 'Time', 'Review', '2026-03-12', null, 30, 80),
  (pg_temp.u(504), pg_temp.u(101), pg_temp.u(401), 'Event', 'Kick-off', '2026-03-20', '2026-03-20T09:00:00+01', 60, null);
insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u(601), pg_temp.u(101), '1', 'Studio Nord');
insert into public.project_entries (id, workspace_id, project, kind, label, supplier, day, minutes, sell, cost) values
  (pg_temp.u(506), pg_temp.u(101), pg_temp.u(401), 'Time', 'Partner hours', pg_temp.u(601), '2026-03-11', 60, 90, 40);

-- ── the open time and sales become the lines of one draft ──
do $$ begin
  perform pg_temp.act_as(1);
  insert into drafts values (1, pg_temp.invoice(101, 401));
end $$;
select is(jsonb_array_length((select answer->'lines' from drafts where n = 1)), 4, 'the three times and the sale are the draft''s lines');
select is((select array_agg(l->>'description' order by o) from drafts, jsonb_array_elements(answer->'lines') with ordinality as t(l, o) where n = 1),
  array['Website · Draft', 'Website · Partner hours', 'Website · Review', 'Website · Hosting'],
  'each line names the project and the entry, the time first');
select is((select array_agg((l->>'quantity')::numeric order by o) from drafts, jsonb_array_elements(answer->'lines') with ordinality as t(l, o) where n = 1),
  array[1.5, 1, 0.5, 1]::numeric[], 'a time is its hours, a sale one piece');
select is((select array_agg((l->>'unit_price')::numeric order by o) from drafts, jsonb_array_elements(answer->'lines') with ordinality as t(l, o) where n = 1),
  array[80, 90, 80, 120]::numeric[], 'at the hourly net and the sale''s net');
select ok((pg_temp.entry(506)).bill is not null and (pg_temp.entry(502)).bill is null,
  'the partner''s time makes its supplier bill as before; own work makes none');
select ok((select answer->>'issued' is null and answer->>'customer' = pg_temp.u(201)::text and answer->>'day' = '2026-03-12' from drafts where n = 1),
  'the answer is the draft for the project''s customer, on the last day of the work');
select ok((pg_temp.entry(501)).invoice = (select (answer->>'draft_id')::uuid from drafts where n = 1)
  and (pg_temp.entry(502)).invoice = (pg_temp.entry(501)).invoice and (pg_temp.entry(503)).invoice = (pg_temp.entry(501)).invoice
  and (pg_temp.entry(504)).invoice is null, 'each billed entry names the draft; the scheduled event stays open');

-- ── a second invoice holds only what was added since; nothing open is refused ──
insert into public.project_entries (id, workspace_id, project, kind, label, day, minutes, sell) values
  (pg_temp.u(505), pg_temp.u(101), pg_temp.u(401), 'Sale', 'Domain', '2026-03-15', 1, 15);
do $$ begin insert into drafts values (2, pg_temp.invoice(101, 401)); end $$;
select is((select jsonb_array_length(answer->'lines') from drafts where n = 2), 1, 'a second invoice holds only the new sale');
select throws_ok($$select pg_temp.invoice(101, 401)$$, 'DKG11', 'nothing open to invoice', 'nothing open is refused');

-- ── a project without a category is created, changed and invoiced ──
do $$ begin
  perform public.project_work_v1(pg_temp.u(101), 'create', jsonb_build_object('id', pg_temp.u(410), 'customer', pg_temp.u(201),
    'title', 'First project', 'category', null, 'starts', '2026-04-01'));
end $$;
select ok((select p.title = 'First project' and p.category is null and p.category_id is null from public.freelance_projects p
  where p.id = pg_temp.u(410)), 'a project is created without a category');
do $$ begin
  perform public.project_work_v1(pg_temp.u(101), 'update', jsonb_build_object('id', pg_temp.u(410), 'customer', pg_temp.u(201),
    'title', 'First project, changed', 'category', ' ', 'starts', '2026-04-01', 'ends', '2026-04-30'));
  perform public.project_work_v1(pg_temp.u(101), 'add', jsonb_build_object('id', pg_temp.u(510), 'project', pg_temp.u(410),
    'kind', 'Time', 'label', 'Drawing', 'day', '2026-04-02', 'minutes', 960, 'sell', 80));
end $$;
select ok((select p.title = 'First project, changed' and p.category is null and p.ends = '2026-04-30' from public.freelance_projects p
  where p.id = pg_temp.u(410)), 'it is changed without one, and an empty text is no category');
do $$ begin insert into drafts values (3, pg_temp.invoice(101, 410)); end $$;
select ok((select l ->> 'description' = 'First project, changed · Drawing' and (l ->> 'quantity')::numeric = 16
  from drafts, jsonb_array_elements(answer -> 'lines') l where n = 3), 'its work is invoiced: two days are sixteen hours');

-- ── refusals ──
select throws_ok($$select pg_temp.invoice(101, 403)$$, 'P0002', null, 'a project of another business is not found');
do $$ begin perform pg_temp.act_as(2); end $$;
select throws_ok($$select pg_temp.invoice(101, 401)$$, 'P0001', 'admins may not issue invoices here',
  'a member without the right to issue invoices may not invoice a project');

select * from finish();
rollback;
