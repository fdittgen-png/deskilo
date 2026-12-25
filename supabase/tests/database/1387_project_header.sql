-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A project says who leads it, how its services are taxed and what it may cost. A save that does not send one of these
-- leaves it as it is, so an app of the last release erases nothing; what is not a colleague, a kind of service, a rate or
-- a cost budget of this business is refused by its name. A save on an older state of the project is refused, and the same
-- save sent twice is answered as replayed. The cost budget is for whoever manages purchases: nobody else sends or reads it.
-- Every line of a draft made from the project carries its kind of service and its rate. Rolled back.
begin;
select plan(42);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00001387' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.act_as(n int, more jsonb default '{}') returns void language sql as $f$
  select set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated') || more)::text, true);
$f$;
-- what the operation answers, or the code and the detail (without one, the sentence) of its refusal
create function pg_temp.got(w int, op text, data jsonb) returns text language plpgsql as $f$
declare
  sentence text;
  detail text;
begin
  return public.project_work_v1(pg_temp.u(w), op, data)::text;
exception when others then
  get stacked diagnostics sentence = message_text, detail = pg_exception_detail;
  return sqlstate || ' ' || coalesce(nullif(detail, ''), sentence);
end
$f$;
create function pg_temp.project(n int) returns public.freelance_projects language sql volatile as $f$
  select * from public.freelance_projects where id = pg_temp.u(n)
$f$;
-- a project as the app of the last release sends it, with what the case adds or changes
create function pg_temp.book(n int, more jsonb default '{}') returns jsonb language sql stable as $f$
  select jsonb_build_object('id', pg_temp.u(n), 'title', 'House extension', 'customer', pg_temp.u(203), 'starts', '2026-01-05') || more
$f$;
-- the four facts of a project and its revision in one line
create function pg_temp.facts(n int) returns text language sql volatile as $f$
  select concat_ws(' ', right(p.lead::text, 3), p.supply, right(p.vat_rate_id::text, 3), p.cost_budget, '#' || p.revision)
    from pg_temp.project(n) p
$f$;
-- the project as the list answers it
create function pg_temp.listed(n int) returns jsonb language sql volatile as $f$
  select x from jsonb_array_elements(public.project_work_v1(pg_temp.u(101), 'list', '{}') -> 'projects') x where x ->> 'id' = pg_temp.u(n)::text
$f$;
-- kind of service and rate of the lines of an entry's draft
create function pg_temp.taxed(n int) returns text language sql volatile as $f$
  select string_agg(concat_ws(' ', l ->> 'supply', coalesce(right(l ->> 'vat_rate_id', 3), case when l ? 'vat_rate_id' then 'null' end)), ',')
    from public.project_entries e join public.standalone_invoice_drafts d on d.id = e.invoice, jsonb_array_elements(d.lines) l
   where e.id = pg_temp.u(n)
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'header1387-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Header 1387 euro', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"standaloneInvoicing": true, "purchases": true, "serviceCategories": true}', '{"admin": ["issueInvoices"]}'),
  (pg_temp.u(102), 'Header 1387 yen', 'FR', 'JPY', 'Asia/Tokyo', pg_temp.u(1), '{"standaloneInvoicing": true, "purchases": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), null, false, false, 'customer', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'exited', '2026-01-01'),
  (pg_temp.u(205), pg_temp.u(101), pg_temp.u(5), false, false, 'active', '2026-01-01'),
  (pg_temp.u(206), pg_temp.u(102), pg_temp.u(1), true, true, 'active', '2026-01-01');
insert into public.vat_rates (id, workspace_id, label, percent, is_default, active) values
  (pg_temp.u(301), pg_temp.u(101), 'Standard', 20, true, true),
  (pg_temp.u(302), pg_temp.u(101), 'Building', 10, false, true),
  (pg_temp.u(303), pg_temp.u(101), 'Former', 7, false, false),
  (pg_temp.u(304), pg_temp.u(102), 'Elsewhere', 10, true, true);
insert into public.service_categories (id, workspace_id, code, label, sort_order) values
  (pg_temp.u(351), pg_temp.u(101), 'design', 'Design', 10);
do $$ begin perform pg_temp.act_as(1); end $$;

-- ── the four facts are kept, and a save that does not name them leaves them ──
select is(pg_temp.got(101, 'create', pg_temp.book(401, jsonb_build_object('lead', pg_temp.u(205), 'supply', 'property',
  'vat_rate_id', pg_temp.u(302), 'cost_budget', '9000.50'))), '{}', 'a project is filed with its lead, its tax and its cost budget');
select is(pg_temp.facts(401), '205 property 302 9000.5000 #1', 'they are there, on the first revision');
select is(pg_temp.got(101, 'update', pg_temp.book(401, '{"title": "House extension, phase 1"}')), '{}', 'an app of the last release saves as before');
select is(pg_temp.facts(401), '205 property 302 9000.5000 #2', 'and erases none of the four; the revision goes up');
select is(pg_temp.got(101, 'update', pg_temp.book(401, '{"lead": null, "cost_budget": 8000}')), '{}', 'a fact that is sent is changed');
select is(pg_temp.facts(401), 'property 302 8000.0000 #3', 'an empty one is taken off, those not sent stay');
select is(pg_temp.got(101, 'create', pg_temp.book(402)), '{}', 'a project is filed without them');
select is(pg_temp.facts(402), '#1', 'and has none');

-- ── what is not of this business is refused by its name ──
select is(pg_temp.got(101, op, pg_temp.book(case op when 'create' then 409 else 401 end, jsonb_build_object('lead', pg_temp.u(n)))),
  'DKG11 {"field": "lead", "reason": "unknown"}', op || ': ' || who || ' does not lead a project')
  from (values ('create', 206, 'a member of another business'), ('update', 206, 'a member of another business'),
    ('update', 203, 'a customer record'), ('update', 204, 'a member who left')) c(op, n, who);
select is(pg_temp.got(101, 'update', pg_temp.book(401, '{"supply": "goods"}')), 'DKG11 {"field": "supply", "reason": "unknown"}',
  'a project is a general service or one on a building');
select is(pg_temp.got(101, 'update', pg_temp.book(401, jsonb_build_object('vat_rate_id', pg_temp.u(n)))),
  'DKG11 {"field": "vat_rate_id", "reason": "unknown"}', what || ' is refused')
  from (values (304, 'a rate of another business'), (303, 'a rate that is switched off')) c(n, what);
select is(pg_temp.got(101, 'update', pg_temp.book(401, jsonb_build_object('cost_budget', amount))), 'DKG11 ' || detail, 'a cost budget of ' || amount || ' is refused')
  from (values ('0', '{"field": "cost_budget", "reason": "not_positive"}'), ('1000000000000', '{"field": "cost_budget", "reason": "too_large"}'),
    ('10.005', '{"field": "cost_budget", "digits": 2, "reason": "precision"}')) c(amount, detail);
select is(pg_temp.got(102, 'create', jsonb_build_object('id', pg_temp.u(410), 'title', 'Tokyo', 'customer', pg_temp.u(206), 'starts', '2026-01-05',
  'cost_budget', '1000.5')), 'DKG11 {"field": "cost_budget", "digits": 0, "reason": "precision"}', 'half a yen is no cost budget');
select is(pg_temp.facts(401), 'property 302 8000.0000 #3', 'a refused save changes nothing');
select throws_ok($$update public.freelance_projects set vat_rate_id = pg_temp.u(304) where id = pg_temp.u(402)$$, 'DKG11', null,
  'the table itself holds no rate of another business');

-- a lead who leaves and a rate that is switched off afterwards do not lock the project
do $$ begin
  perform pg_temp.got(101, 'update', pg_temp.book(401, jsonb_build_object('lead', pg_temp.u(205))));
  update public.members set status = 'exited' where id = pg_temp.u(205);
  update public.vat_rates set active = false where id = pg_temp.u(302);
end $$;
select is(pg_temp.got(101, 'update', pg_temp.book(401, jsonb_build_object('lead', pg_temp.u(205), 'vat_rate_id', pg_temp.u(302), 'title', 'Phase 2'))),
  '{}', 'a project keeps the lead and the rate it has, also after they left the lists');
select is(pg_temp.facts(401), '205 property 302 8000.0000 #5', 'both stand');

-- ── a save on an older state, and the same save sent twice ──
select is(pg_temp.got(101, 'update', pg_temp.book(402, '{"category": "design", "hours": 25.004, "expected_revision": 1}')), '{"revision": 2}',
  'a save that names the state it read answers the next one');
select is(pg_temp.got(101, 'update', pg_temp.book(402, '{"category": "design", "hours": 25.004, "expected_revision": 1}')),
  '{"replayed": true, "revision": 2}', 'the same save after a lost answer is replayed, also when the category was filed under its name in the list');
select is(pg_temp.facts(402), '#2', 'and is there once');
select is(pg_temp.got(101, 'update', pg_temp.book(402, '{"category": "design", "hours": 30, "expected_revision": 1}')),
  'DK409 {"reason": "project_changed"}', 'another save on the older state is refused');
select is(pg_temp.got(101, 'update', pg_temp.book(402, '{"category": "audit", "hours": 25, "expected_revision": 1}')),
  'DK409 {"reason": "project_changed"}', 'so is one with another category');
select ok((select p.hours = 25 and p.category = 'Design' and p.category_id = pg_temp.u(351) from pg_temp.project(402) p), 'what was saved first stands');
select is(pg_temp.got(101, 'update', pg_temp.book(402)), '{}', 'a save that names no state is not measured by it');
select is(pg_temp.got(101, 'update', pg_temp.book(402, '{"expected_revision": 1}')),
  'DK409 {"reason": "project_changed"}', 'two saves later the first state is gone, whatever is sent');
select is(pg_temp.got(101, 'update', pg_temp.book(499, '{"expected_revision": 1}')), 'DKG11 {"field": "project", "reason": "unknown"}',
  'a project that is not there is unknown, not changed');

-- ── every line of a draft carries the kind of service and the rate ──
do $$ begin
  perform public.project_work_v1(pg_temp.u(101), 'add', jsonb_build_object('id', pg_temp.u(n), 'project', pg_temp.u(p), 'kind', kind,
    'label', 'Work ' || n, 'day', '2026-03-10', 'minutes', 60, 'sell', 80))
    from (values (501, 401, 'Time'), (502, 401, 'Sale'), (504, 402, 'Time')) c(n, p, kind);
  perform public.project_work_v1(pg_temp.u(101), 'invoice', jsonb_build_object('project', pg_temp.u(p))) from unnest(array[401, 402]) p;
  perform public.project_work_v1(pg_temp.u(101), 'add', jsonb_build_object('id', pg_temp.u(n), 'project', pg_temp.u(p), 'kind', 'Time',
    'label', 'Work ' || n, 'day', '2026-03-11', 'minutes', 60, 'sell', 80)) from (values (503, 401), (505, 402)) c(n, p);
  perform public.project_work_v1(pg_temp.u(101), 'bill', jsonb_build_object('id', pg_temp.u(n), 'project', pg_temp.u(p)))
    from (values (503, 401), (505, 402)) c(n, p);
end $$;
select is(pg_temp.taxed(501), 'property 302,property 302', 'the invoice of a project on a building says so on each line, with its rate');
select is(pg_temp.taxed(503), 'property 302', 'so does the bill of one entry');
select is(pg_temp.taxed(504), 'general', 'a project that says nothing is a general service at the rate of the business');
select is(pg_temp.taxed(505), 'general', 'also for one entry');

-- ── the cost budget is for whoever manages purchases ──
select is(pg_temp.listed(401) ->> 'cost_budget', '8000.0000', 'the owner reads the cost budget in the list');
do $$ begin perform pg_temp.act_as(2); end $$;
select ok((select not x ? 'cost_budget' and x ? 'lead' and x ? 'revision' from pg_temp.listed(401) x),
  'who does not manage purchases gets no key for it, and reads the rest');
select is(pg_temp.got(101, op, pg_temp.book(n, '{"cost_budget": null}')), 'DKN01 {"reason": "purchases"}', op || ': nor may that person send it')
  from (values ('create', 409), ('update', 401)) c(op, n);
select is(pg_temp.got(101, 'update', pg_temp.book(401, '{"supply": "general"}')), '{}', 'the rest of the project is that person''s to save');
select is(pg_temp.facts(401), '205 general 302 8000.0000 #6', 'and the cost budget is still there');

select * from finish();
rollback;
