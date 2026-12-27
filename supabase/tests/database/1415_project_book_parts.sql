-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The project book is read in parts (1415). 100 projects hold 8,000 entries, one of them 2,300 with their drafts, time that waits
-- and the work of suppliers. No answer holds more than 1,000 entries, and the parts together say of a project, and of the dated
-- work of a month, what 'list' says of it, to who manages purchases and to who does not. Read as well: a refusal for each thing
-- that is missing or turned round, the project of another business, a cursor taken from another project, an entry that moves
-- between two parts, and a person who may not invoice. Rolled back.
begin;
select plan(47);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-1415' || lpad(n::text, 8, '0'))::uuid;
$$;
create function pg_temp.act_as(n int) returns void language sql as $f$
  select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
$f$;
-- what person n is answered, or the code and the detail (without one, the sentence) of the refusal
create function pg_temp.got(n int, op text, data jsonb, w int default 101) returns text language plpgsql as $f$
declare
  sentence text;
  detail text;
begin
  perform pg_temp.act_as(n);
  return public.project_work_v1(pg_temp.u(w), op, data)::text;
exception when others then
  get stacked diagnostics sentence = message_text, detail = pg_exception_detail;
  return sqlstate || ' ' || coalesce(nullif(detail, ''), sentence);
end
$f$;
create temporary table part (who int, what text, n int, answer jsonb);
-- reads a question to its end as the app does, and keeps each answer; a question that never ends stops at the twentieth part
create function pg_temp.read_on(who int, what text, op text, data jsonb) returns void language plpgsql as $f$
declare
  answer jsonb;
  after jsonb := '{}';
begin
  for n in 1..20 loop
    answer := pg_temp.got(who, op, data || after)::jsonb;
    insert into part values (who, what, n, answer);
    exit when jsonb_typeof(answer -> 'next') is distinct from 'object';
    after := jsonb_build_object('after', answer -> 'next');
  end loop;
exception when others then insert into part values (who, what, 0, jsonb_build_object('refused', sqlerrm));
end
$f$;
create view pg_temp.told as
  select p.who, p.what, p.n, e.o, e.x from part p, jsonb_array_elements(p.answer -> 'entries') with ordinality e(x, o);
-- the entries 'list' says of a book, once for each person
create temporary table listed (who int, x jsonb);
-- how many of a question's entries say, key by key, what the list says of them
create function pg_temp.same(who int, what text) returns bigint language sql stable as $f$
  select count(*) from pg_temp.told t join listed l on l.who = t.who and l.x ->> 'id' = t.x ->> 'id'
   where t.who = same.who and t.what = same.what and (t.x ? 'state') = (l.x ? 'state')
    and t.x = (select jsonb_object_agg(k, l.x -> k) from jsonb_object_keys(t.x) k)
$f$;
-- the number and size of the parts, and what they hold: '1000 1000 300 of 2300'
create function pg_temp.sizes(who int, what text) returns text language sql stable as $f$
  select string_agg(jsonb_array_length(answer -> 'entries')::text, ' ' order by n) || ' of '
     || (select count(distinct t.x ->> 'id') from pg_temp.told t where t.who = sizes.who and t.what = sizes.what)
    from part p where p.who = sizes.who and p.what = sizes.what
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'parts1415-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 6) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address) values
  (pg_temp.u(101), 'Parts 1415', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"invoicing": true, "standaloneInvoicing": true, "purchases": true}',
   '{"co_owner": ["issueInvoices"], "admin": ["viewFinances"]}', 'vat_registered', 'FR40303265045', '30326504500014',
   '4 avenue de Castelnau', 'Pézenas', '34120', '4 avenue de Castelnau, 34120 Pézenas'),
  (pg_temp.u(102), 'Parts 1415 elsewhere', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(5), '{"standaloneInvoicing": true}', '{}', 'not_subject', '', '', '', '', '', '');
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, co_owner, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'none', 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, true, 'none', 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'none', 'active', '2026-01-01'),
  (pg_temp.u(205), pg_temp.u(101), pg_temp.u(6), false, false, 'none', 'active', '2026-01-01'),
  (pg_temp.u(206), pg_temp.u(102), pg_temp.u(5), true, true, 'none', 'active', '2026-01-01');
insert into public.profiles (id, display_name, street, postal_code, city, country_code) values (pg_temp.u(6), 'Ada Payer', '1 rue Haute', '34120', 'Pézenas', 'FR')
  on conflict (id) do update set display_name = excluded.display_name, street = excluded.street, postal_code = excluded.postal_code,
    city = excluded.city, country_code = excluded.country_code;
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from) values
  (pg_temp.u(301), pg_temp.u(101), 'Standard', 20, 'S', true, true, '2000-01-01');
insert into public.suppliers (id, workspace_id, supplier_number, name)
select pg_temp.u(600 + n), pg_temp.u(101), n::text, 'Supplier ' || n from generate_series(1, 3) n;
-- project 1 is the big one; the other 99 share what is left
insert into public.freelance_projects (id, workspace_id, customer, title, starts, budget, cost_budget)
select pg_temp.u(1000 + n), pg_temp.u(101), pg_temp.u(205), 'Project ' || n, date '2026-01-01' - n, 5000, case when n % 2 = 0 then 900 end
  from generate_series(1, 100) n;
insert into public.freelance_projects (id, workspace_id, customer, title, starts) values
  (pg_temp.u(1999), pg_temp.u(102), pg_temp.u(206), 'Elsewhere', '2026-01-01');
insert into public.project_entries (id, workspace_id, project, kind, label, day, minutes, at_time, supplier, sell, cost_net, worker, done_on, billable, review)
select pg_temp.u(10000 + n), pg_temp.u(101), pg_temp.u(1001 + case when n <= 2300 then 0 else 1 + n % 99 end), k.kind, 'Work ' || n, d.day, 60,
   case when n % 3 = 0 then d.day + make_interval(hours => 8 + n % 9) end, s.supplier,
   case when k.kind in ('Time', 'Sale') then 80 end, case when s.supplier is not null then 40 + n % 7 end,
   case when s.supplier is null and k.kind in ('Time', 'Event') then pg_temp.u(204) end, case when k.kind = 'Event' and n % 4 = 0 then d.day end,
   k.kind not in ('Time', 'Sale') or n % 11 <> 0,
   case when k.kind = 'Time' and s.supplier is null and n % 13 = 0 then case when n % 2 = 0 then 'awaiting' else 'returned' end end
  from generate_series(1, 8000) n
   cross join lateral (select case n % 10 when 0 then 'Sale' when 1 then 'Event' when 2 then 'Purchase' else 'Time' end kind) k
   cross join lateral (select date '2026-01-05' + n % 340 as day) d
   cross join lateral (select case when k.kind = 'Purchase' or (k.kind = 'Time' and n % 5 = 0) then pg_temp.u(601 + n % 2) end supplier) s;
insert into public.project_entries (id, workspace_id, project, kind, label, day, minutes, sell) values
  (pg_temp.u(9001), pg_temp.u(102), pg_temp.u(1999), 'Time', 'Elsewhere', '2026-03-02', 60, 80);
-- some of the big project's work stands on a draft; the line of one of them was taken out of it again
do $$ begin
  perform pg_temp.got(1, 'invoice', jsonb_build_object('project', pg_temp.u(1001), 'request_id', pg_temp.u(9500), 'bills', false,
    'entries', jsonb_build_array(pg_temp.u(10003), pg_temp.u(10010), pg_temp.u(10014))));
  update public.project_entries set invoice_line = gen_random_uuid() where id = pg_temp.u(10003);
  for who in 1..2 loop
    insert into listed select who, x from jsonb_array_elements(pg_temp.got(who, 'list', '{"states": true}')::jsonb -> 'entries') x;
    perform pg_temp.read_on(who, 'big', 'entries', jsonb_build_object('project', pg_temp.u(1001)));
    perform pg_temp.read_on(who, 'small', 'entries', jsonb_build_object('project', pg_temp.u(1002)));
    perform pg_temp.read_on(who, 'march', 'dated', '{"from": "2026-03-01T00:00:00Z", "to": "2026-04-01T00:00:00Z"}');
    perform pg_temp.read_on(who, 'year', 'dated', '{"from": "2026-01-01T00:00:00Z", "to": "2027-01-01T00:00:00Z"}');
  end loop;
end $$;
select is((select count(*) from listed where who = 1), 8000::bigint, 'the list still says everything at once');
select ok((select count(*) from listed where who = 1 and x ->> 'state' = 'in_review') = 2
  and exists(select from listed where who = 1 and x ->> 'state' = 'returned') and exists(select from listed where who = 1 and x ->> 'state' = 'awaiting'),
  'the book holds work on a draft, and time that waits or was returned');

-- ── no answer is longer than 1,000 entries ──
select is((select max(jsonb_array_length(answer -> 'entries')) from part), 1000, 'no answer holds more than 1,000 entries');
select is(pg_temp.sizes(1, 'big'), '1000 1000 300 of 2300', 'the big project comes in three parts, each entry once');
select is(pg_temp.sizes(1, 'small'), (select c || ' of ' || c from (select count(*) c from listed where who = 1 and x ->> 'project' = pg_temp.u(1002)::text) y),
  'a small one in one part');
select ok((select answer -> 'next' = 'null' and answer ? 'next' from part where who = 1 and what = 'small'), 'whose answer says that nothing follows');
select ok((select bool_and((answer ->> 'total')::int = 2300) from part where who = 1 and what = 'big'), 'each part says how many entries there are in all');

-- ── the parts say what the list says ──
select is(pg_temp.same(1, 'big'), 2300::bigint, 'the parts of the big project say what the list says of it');
select is(pg_temp.same(1, 'small'), (select count(*) from listed where who = 1 and x ->> 'project' = pg_temp.u(1002)::text), 'and so for a small one');
select is((select string_agg(distinct k, ' ' order by k) from (select k collate "C" k from pg_temp.told t, jsonb_object_keys(t.x) k where who = 1) y),
  'at_time bill cost cost_net created_by_user day done_on id invoice item kind label minutes project quantity sell state supplier unit variant worker',
  'only what the app reads is sent');
select is((select x -> 'invoice' from pg_temp.told where who = 1 and what = 'big' and x ->> 'id' = pg_temp.u(10003)::text), 'null'::jsonb,
  'an entry whose line was taken out of its draft names no draft');
select ok((select count(*) = 2300 and bool_and(sorted) from (select (x ->> 'day', coalesce((x ->> 'at_time')::timestamptz, 'infinity'))
   is not distinct from (first_value(x ->> 'day') over rows_now, first_value(coalesce((x ->> 'at_time')::timestamptz, 'infinity')) over rows_now) sorted
   from (select x, row_number() over (order by n, o) at, row_number() over (order by x ->> 'day' desc, coalesce((x ->> 'at_time')::timestamptz, 'infinity'), x ->> 'id') due
     from pg_temp.told where who = 1 and what = 'big') y where at = due window rows_now as (partition by at)) z),
  'the last day comes first, and in it the first hour, over all parts');

-- ── the dated work of a month, and of a year ──
create function pg_temp.dated(who int, since timestamptz, until timestamptz) returns bigint language sql stable as $f$
  select count(*) from listed l where l.who = dated.who and (x ->> 'at_time')::timestamptz >= since and (x ->> 'at_time')::timestamptz < until
$f$;
select ok(pg_temp.dated(1, '2026-03-01Z', '2026-04-01Z') between 100 and 999, 'a month holds some hundred dated entries');
select is(pg_temp.same(1, 'march'), pg_temp.dated(1, '2026-03-01Z', '2026-04-01Z'), 'they say what the list says of them');
select ok((select count(distinct x ->> 'project') > 30 from pg_temp.told where who = 1 and what = 'march'), 'whatever their project');
select is(pg_temp.same(1, 'year'), pg_temp.dated(1, '2026-01-01Z', '2027-01-01Z'), 'a year comes in several parts and is whole');
select ok((select count(*) from part where who = 1 and what = 'year') = 3
  and (select count(*) = count(distinct x ->> 'id') from pg_temp.told where who = 1 and what = 'year'), 'with no entry twice');
select ok((select bool_and(at = due) from (select row_number() over (order by n, o) at, row_number() over (order by (x ->> 'at_time')::timestamptz, x ->> 'id') due
  from pg_temp.told where who = 1 and what = 'year') y), 'the earliest first');
do $$ begin
  perform pg_temp.read_on(1, 'edge', 'dated', jsonb_build_object('from', x ->> 'at_time', 'to', (x ->> 'at_time')::timestamptz + interval '1 hour'))
    from listed where who = 1 and x ->> 'id' = pg_temp.u(10003)::text;
  perform pg_temp.read_on(1, 'before', 'dated', jsonb_build_object('to', x ->> 'at_time', 'from', (x ->> 'at_time')::timestamptz - interval '1 hour'))
    from listed where who = 1 and x ->> 'id' = pg_temp.u(10003)::text;
end $$;
select ok(exists(select from pg_temp.told where what = 'edge' and x ->> 'id' = pg_temp.u(10003)::text)
  and not exists(select from pg_temp.told where what = 'before' and x ->> 'id' = pg_temp.u(10003)::text), 'an hour belongs to the days that begin with it, not to those that end there');

-- ── the projects ──
create function pg_temp.projects(who int, op text) returns jsonb language sql volatile as $f$ select pg_temp.got(who, op, '{}')::jsonb -> 'projects' $f$;
create function pg_temp.same_projects(who int) returns bigint language sql volatile as $f$
  select count(*) from jsonb_array_elements(pg_temp.projects(who, 'projects')) with ordinality p(x, o)
   join jsonb_array_elements(pg_temp.projects(who, 'list')) with ordinality l(x, o) using (o)
   where p.x = (select jsonb_object_agg(k, l.x -> k) from jsonb_object_keys(p.x) k)
$f$;
select is(pg_temp.same_projects(1), 100::bigint, 'the projects are those of the list, in its order');
select is((select string_agg(k, ' ' order by k collate "C") from jsonb_object_keys(pg_temp.projects(1, 'projects') -> 0) k),
  'budget category category_id closed_on cost_budget customer ends hours id lead place_country place_vat_reviewed revision starts supply title vat_rate_id', 'with what the app reads of them');
select ok(not (pg_temp.got(1, 'projects', '{}')::jsonb ? 'entries'), 'and no entry beside them');
select is(pg_temp.same_projects(2), 100::bigint, 'who does not manage purchases is told the projects as well');
select ok(not jsonb_path_exists(pg_temp.projects(2, 'projects'), '$[*].cost_budget'), 'without what they may cost');

-- ── who does not manage purchases ──
select is(pg_temp.same(2, 'big'), (select count(*) from listed where who = 2 and x ->> 'project' = pg_temp.u(1001)::text), 'is told what the list tells them');
select ok(pg_temp.same(2, 'big') between 1 and 2299 and (select bool_and((answer ->> 'total')::int = pg_temp.same(2, 'big')) from part where who = 2 and what = 'big'),
  'no entry of a supplier, and not how many there are');
select is(pg_temp.same(2, 'march'), pg_temp.dated(2, '2026-03-01Z', '2026-04-01Z'), 'nor among the dated ones');
select ok(not exists(select from pg_temp.told where who = 2 and x ?| array['bill', 'cost', 'cost_net', 'supplier'])
  and not exists(select from part where who = 2 and answer ? 'last_costs'), 'no cost, no supplier and no bill');

-- ── the last price of a supplier ──
select is((select answer -> 'last_costs' from part where who = 1 and what = 'small' and n = 1),
  (select jsonb_object_agg(s, c) from (select distinct on (x ->> 'supplier') x ->> 'supplier' s, x -> 'cost_net' c from listed where who = 1 and x ->> 'kind' = 'Time'
    and x ->> 'supplier' is not null order by x ->> 'supplier', x ->> 'day' desc, coalesce((x ->> 'at_time')::timestamptz, 'infinity'), x ->> 'id') y),
  'the first part says what each supplier asked last for an hour, on any project');
select is((select string_agg(n::text, ' ') from part where who = 1 and what = 'big' and answer ? 'last_costs'), '1', 'and only the first');
select ok(not exists(select from part where what in ('march', 'year') and answer ? 'last_costs'), 'the calendar is not told');

-- ── time that waits ──
select ok((select count(*) > 10 and bool_and(x ->> 'state' in ('awaiting', 'returned')) from pg_temp.told t join public.project_entries e on e.id = (t.x ->> 'id')::uuid
   where who = 1 and what = 'big' and e.review is not null), 'time that waits or was returned says so');
select is((pg_temp.got(1, 'overview', jsonb_build_object('project', pg_temp.u(1001)))::jsonb ->> 'minutes_posted')::bigint,
  (select sum((x ->> 'minutes')::int) from pg_temp.told where who = 1 and what = 'big' and x ->> 'kind' = 'Time' and x ->> 'state' not in ('awaiting', 'returned')
    and (x ->> 'day')::date <= public.workspace_today(pg_temp.u(101))), 'and is in no total');

-- ── a cursor is a place in the order, and opens nothing ──
select ok((select bool_and(x ->> 'project' = pg_temp.u(1002)::text) and count(*) > 0 from jsonb_array_elements(pg_temp.got(1, 'entries', jsonb_build_object('project', pg_temp.u(1002),
  'after', (select answer -> 'next' from part where who = 1 and what = 'big' and n = 1)))::jsonb -> 'entries') x), 'the cursor of another project answers only this one''s entries');
select is(pg_temp.got(1, 'entries', jsonb_build_object('project', pg_temp.u(1001), 'after', 'later')), 'DKG11 {"field": "after", "reason": "invalid"}', 'a cursor that is none is refused');
select is(pg_temp.got(1, 'dated', '{"from": "2026-03-01T00:00:00Z", "to": "2026-04-01T00:00:00Z", "after": {"day": "2026-03-01"}}'),
  'DKG11 {"field": "after", "reason": "invalid"}', 'and so is one of the other question');
-- the entry that would come last moves to the front between two parts: the total tells the reader that one is missing
do $$ declare one jsonb; begin
  one := pg_temp.got(1, 'entries', jsonb_build_object('project', pg_temp.u(1001)))::jsonb;
  update public.project_entries set day = '2027-06-01' where id = (select (x ->> 'id')::uuid from pg_temp.told where who = 1 and what = 'big' order by n desc, o desc limit 1);
  insert into part values (1, 'moved', 1, one);
  insert into part values (1, 'moved', 2, pg_temp.got(1, 'entries', jsonb_build_object('project', pg_temp.u(1001), 'after', one -> 'next'))::jsonb);
  insert into part values (1, 'moved', 3, pg_temp.got(1, 'entries', jsonb_build_object('project', pg_temp.u(1001), 'after', (select answer -> 'next' from part where what = 'moved' and n = 2)))::jsonb);
end $$;
select is(pg_temp.sizes(1, 'moved') || ', ' || (select answer ->> 'total' from part where what = 'moved' and n = 3), '1000 1000 299 of 2299, 2300',
  'an entry that moved to the front while it was read is missed by the total');

-- ── refused by name ──
select is(pg_temp.got(1, 'entries', jsonb_build_object('project', pg_temp.u(1999))), 'DKG11 {"field": "project", "reason": "unknown"}', 'the project of another business is unknown, not empty');
select is(pg_temp.got(1, 'entries', '{}'), 'DKG11 {"field": "project", "reason": "unknown"}', 'and so is none');
select is(pg_temp.got(1, 'dated', '{"to": "2026-04-01T00:00:00Z"}'), 'DKG11 {"field": "from", "reason": "missing"}', 'the dated work needs a begin');
select is(pg_temp.got(1, 'dated', '{"from": "2026-04-01T00:00:00Z"}'), 'DKG11 {"field": "to", "reason": "missing"}', 'and an end');
select is(pg_temp.got(1, 'dated', '{"from": "2026-04-01T00:00:00Z", "to": "2026-03-01T00:00:00Z"}'), 'DKG11 {"field": "to", "reason": "before_start"}', 'that comes after it');
select is(pg_temp.got(1, 'dated', '{"from": "2026-01-01T00:00:00Z", "to": "2027-02-06T00:00:00Z"}'), 'DKG11 {"field": "to", "reason": "too_long"}', 'by no more than 400 days');
select is(left(pg_temp.got(1, 'dated', '{"from": "2026-01-01T00:00:00Z", "to": "2027-02-05T00:00:00Z"}'), 1), '{', 'which are answered');
select is((select string_agg(distinct left(pg_temp.got(3, o, d || jsonb_build_object('project', pg_temp.u(1001))), 5), ' ')
   from (values ('projects', '{}'::jsonb), ('entries', '{}'), ('dated', '{"from": "2026-03-01T00:00:00Z", "to": "2026-04-01T00:00:00Z"}')) y(o, d)),
  left(pg_temp.got(3, 'list', '{}'), 5), 'who may not invoice is refused all three as the list is refused');
select ok(left(pg_temp.got(5, 'projects', '{}'), 1) <> '{' and jsonb_array_length(pg_temp.got(5, 'projects', '{}', 102)::jsonb -> 'projects') = 1, 'and so is a person of another business, who reads their own');
select ok(not has_function_privilege('authenticated', 'public.project_book_part(uuid, text, jsonb)', 'execute'), 'the part is asked for at the door only');
select * from finish();
rollback;
