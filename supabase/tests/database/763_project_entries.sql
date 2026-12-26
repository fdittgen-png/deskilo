-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What project_work_v1 does with the entries of a project, one by one: 'add' files each of the five kinds as it was sent,
-- 'convert' makes a scheduled event the time it became, 'bill' makes the sales draft or the supplier's bill of one entry,
-- 'remove' takes out what has no document yet, 'draft' answers the draft of an entry. Each with its refusals, by code and
-- detail, and with who may ask for what: the owner may, somebody who only reads the finances, a member without rights and
-- the owner of another business are refused every operation. Rolled back.
begin;
select plan(69);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005407' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.act_as(n int) returns void language sql as $f$
  select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
$f$;
-- what the operation answers, or the code and the detail (without one, the sentence) of its refusal
create function pg_temp.got(op text, data jsonb, w int default 101) returns text language plpgsql as $f$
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
create function pg_temp.entry(n int) returns public.project_entries language sql stable as $f$
  select * from public.project_entries where id = pg_temp.u(n)
$f$;
-- an entry as the app sends it: ninety minutes on 10 March on the project 401, with what the case adds
create function pg_temp.sent(n int, kind text, more jsonb default '{}') returns jsonb language sql stable as $f$
  select jsonb_build_object('id', pg_temp.u(n), 'project', pg_temp.u(401), 'kind', kind, 'label', kind || ' ' || n,
    'day', '2026-03-10', 'minutes', 90) || more
$f$;
create function pg_temp.key(n int) returns jsonb language sql stable as $f$
  select jsonb_build_object('id', pg_temp.u(n), 'project', pg_temp.u(401))
$f$;
-- whether the row holds every value that was sent
create function pg_temp.filed(data jsonb) returns boolean language sql stable as $f$
  select coalesce((select to_jsonb(e) @> (data - 'at_time') and e.at_time is not distinct from (data ->> 'at_time')::timestamptz
    from public.project_entries e where e.id = (data ->> 'id')::uuid), false)
$f$;
-- how many sales drafts and supplier bills the business holds; volatile, so it also counts what its own statement made
create function pg_temp.documents() returns text language sql volatile as $f$
  select (select count(*) from public.standalone_invoice_drafts where workspace_id = pg_temp.u(101)) || ' drafts, '
    || (select count(*) from public.purchase_documents where workspace_id = pg_temp.u(101)) || ' bills'
$f$;
create temporary table answers (step text primary key, got text);

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'entries5407-' || n || '@example.test', '',
  now(), now(), now() from generate_series(1, 5) n;
-- an administrator reads the finances here, a co-owner issues invoices without seeing the purchases, a member has no right
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Entries 5407 A', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"standaloneInvoicing": true, "purchases": true}',
   '{"admin": ["viewFinances"], "co_owner": ["issueInvoices"], "member": []}'),
  (pg_temp.u(102), 'Entries 5407 B', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(4), '{"standaloneInvoicing": true, "purchases": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, co_owner, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'none', 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'none', 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'none', 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(102), pg_temp.u(4), true, true, 'none', 'active', '2026-01-01'),
  (pg_temp.u(205), pg_temp.u(101), pg_temp.u(5), false, false, 'active', 'active', '2026-01-01');
insert into public.suppliers (id, workspace_id, supplier_number, name, status) values
  (pg_temp.u(601), pg_temp.u(101), '1', 'Studio Nord', 'active'),
  (pg_temp.u(602), pg_temp.u(101), '2', 'Studio Sud', 'archived');
insert into public.freelance_projects (id, workspace_id, customer, title, starts, ends) values
  (pg_temp.u(401), pg_temp.u(101), pg_temp.u(201), 'Website', '2026-01-05', '2026-06-30'),
  (pg_temp.u(402), pg_temp.u(101), pg_temp.u(201), 'Rights', '2026-01-05', '2026-06-30');

-- ── add: each kind is filed as it was sent ──
create temporary table kinds as
select n, kind, pg_temp.sent(n, kind, more) as data from (values
  (501, 'Time', '{"sell": 80}'::jsonb),
  (502, 'Sale', '{"sell": 120.5, "minutes": 1}'),
  (503, 'Purchase', jsonb_build_object('supplier', pg_temp.u(601), 'cost_net', 52.5, 'minutes', 1)),
  (504, 'Event', '{"at_time": "2026-03-10T09:00:00+01:00"}'),
  (505, 'Partner', jsonb_build_object('supplier', pg_temp.u(601)))) as k(n, kind, more);
do $$
declare k record;
begin
  perform pg_temp.act_as(1);
  for k in select * from kinds order by n loop
    insert into answers values ('add ' || k.kind, pg_temp.got('add', k.data));
  end loop;
end $$;
select is((select got from answers where step = 'add ' || kind), '{}', 'add ' || kind || ' answers an empty object') from kinds order by n;
select ok(pg_temp.filed(data), kind || ' is filed as it was sent') from kinds order by n;

-- ── add: what is refused ──
select is(pg_temp.got('add', pg_temp.sent(511, 'Time', '{"sell": 80, "day": "2026-07-01"}')),
  'DKG11 {"field": "day", "reason": "outside_project"}', 'a day outside the project is refused');
select is(pg_temp.got('add', pg_temp.sent(511, 'Event', '{"day": "2026-06-30", "at_time": "2026-06-30T23:30:00+02:00"}')),
  'DKG11 {"field": "day", "reason": "outside_project"}', 'an event that ends after the project''s last day is refused');
select is(pg_temp.got('add', pg_temp.sent(511, 'Partner', jsonb_build_object('supplier', pg_temp.u(602)))),
  'DKG11 {"field": "supplier", "reason": "unknown"}', 'a supplier who is not active is refused');
do $$ begin
  perform pg_temp.act_as(5);
  insert into answers values ('add without purchases', pg_temp.got('add', pg_temp.sent(511, 'Partner', jsonb_build_object('supplier', pg_temp.u(601)))));
  perform pg_temp.act_as(1);
end $$;
select is((select got from answers where step = 'add without purchases'), 'DKN01 {"reason": "purchases"}',
  'a supplier named by somebody who may not manage purchases is refused');
select ok((pg_temp.entry(511)).id is null, 'a refused entry is not filed');

-- ── convert: the event becomes the time that was spent ──
do $$ begin
  insert into answers values ('convert', pg_temp.got('convert', pg_temp.sent(504, 'Time', '{"sell": 75, "minutes": 45, "label": "Kick-off held"}')));
end $$;
select is((select got from answers where step = 'convert'), '{}', 'convert answers an empty object');
select ok(pg_temp.filed(pg_temp.sent(504, 'Time', '{"sell": 75, "minutes": 45, "label": "Kick-off held"}')),
  'the time has the event''s id and what was sent');
select is((select count(*)::int from public.project_entries where project = pg_temp.u(401) and kind = 'Event'), 0, 'the event is gone');
select is(pg_temp.got('convert', pg_temp.sent(504, 'Time', '{"sell": 90}')),
  'DK409 {"reason": "event_changed"}', 'an event converted meanwhile is refused as changed');
select ok((pg_temp.entry(504)).sell = 75, 'the time made first stays as it was');

-- ── bill: a time makes a sales draft, a purchase the supplier's bill, once ──
do $$ begin
  insert into answers values ('bill time', pg_temp.got('bill', pg_temp.key(501)) || ' ' || pg_temp.documents());
  insert into answers values ('bill time again', pg_temp.got('bill', pg_temp.key(501)) || ' ' || pg_temp.documents());
  insert into answers values ('bill purchase', pg_temp.got('bill', pg_temp.key(503)) || ' ' || pg_temp.documents());
  insert into answers values ('bill purchase again', pg_temp.got('bill', pg_temp.key(503)) || ' ' || pg_temp.documents());
end $$;
select is((select got from answers where step = 'bill time'), '{} 1 drafts, 0 bills', 'a time makes one sales draft');
select is((select jsonb_agg(jsonb_build_array(l -> 'description', (l ->> 'quantity')::numeric, l -> 'unit_price', l -> 'unit' -> 'code'))
  from public.standalone_invoice_drafts d, jsonb_array_elements(d.lines) l where d.id = (pg_temp.entry(501)).invoice),
  '[["Website · Time 501", 1.5, "80.00", "hour"]]'::jsonb, 'of one line: its hours at the hourly price');
select is((select got from answers where step = 'bill time again'), '{} 1 drafts, 0 bills', 'a second call makes nothing');
select is((select got from answers where step = 'bill purchase'), '{} 1 drafts, 1 bills', 'a purchase makes the supplier''s bill and no sales draft');
select ok((select d.supplier_id = pg_temp.u(601) and d.state = 'draft' and (pg_temp.entry(503)).invoice is null
  from public.purchase_documents d where d.id = (pg_temp.entry(503)).bill), 'a draft of that supplier, which the entry names');
select is((select got from answers where step = 'bill purchase again'), '{} 1 drafts, 1 bills', 'a second call makes no second bill');
do $$ begin perform pg_temp.got('add', pg_temp.sent(506, 'Event', '{"at_time": "2026-03-12T09:00:00+01:00", "day": "2026-03-12"}')); end $$;
select is(pg_temp.got('bill', pg_temp.key(506)), 'DKG11 {"field": "op", "reason": "invalid"}', 'an event is not billed');
select is(pg_temp.got('bill', pg_temp.key(505)), 'DKG11 {"field": "op", "reason": "invalid"}', 'nor is a partner');

-- ── remove: what has no document goes, what has one stays ──
do $$ begin insert into answers values ('remove', pg_temp.got('remove', pg_temp.key(506))); end $$;
select ok((select got = '{}' from answers where step = 'remove') and (pg_temp.entry(506)).id is null, 'an open entry is taken out');
select is(pg_temp.got('remove', pg_temp.key(501)), 'DKG11 {"field": "op", "reason": "invalid"}', 'an entry with a document is not');
select ok((pg_temp.entry(501)).id is not null, 'and stays');

-- ── draft: the sales draft of an entry ──
select is((public.project_work_v1(pg_temp.u(101), 'draft', pg_temp.key(501)) - 'lines'),
  jsonb_build_object('draft_id', (pg_temp.entry(501)).invoice, 'revision', 1, 'issued', null, 'day', '2026-03-10', 'due', null,
    'reference', '', 'order', '', 'customer', pg_temp.u(201)), 'the draft of a billed entry is answered');
select is(pg_temp.got('draft', pg_temp.key(502)), 'DKG11 {"field": "op", "reason": "invalid"}', 'an entry without a draft has none to answer');

-- ── who may ask for what: the three who may not ask first, so what the owner does after them is done for the first time ──
insert into public.project_entries (id, workspace_id, project, kind, label, day, at_time, minutes, sell) values
  (pg_temp.u(521), pg_temp.u(101), pg_temp.u(402), 'Event', 'Talk', '2026-03-10', '2026-03-10T09:00:00+01', 60, null),
  (pg_temp.u(522), pg_temp.u(101), pg_temp.u(402), 'Sale', 'Hosting', '2026-03-11', null, 1, 120),
  (pg_temp.u(523), pg_temp.u(101), pg_temp.u(402), 'Sale', 'Domain', '2026-03-12', null, 1, 15);
create temporary table asks as
select step, op, jsonb_build_object('id', pg_temp.u(n), 'project', pg_temp.u(402)) || more as data from (values
  (1, 'list', 0, '{}'::jsonb),
  (2, 'create', 411, jsonb_build_object('customer', pg_temp.u(201), 'title', 'New', 'starts', '2026-02-01')),
  (3, 'update', 411, jsonb_build_object('customer', pg_temp.u(201), 'title', 'Renamed', 'starts', '2026-02-01')),
  (4, 'add', 524, '{"kind": "Time", "label": "Work", "day": "2026-03-10", "minutes": 60, "sell": 80}'),
  (5, 'convert', 521, '{"kind": "Time", "label": "Talk", "day": "2026-03-10", "minutes": 60, "sell": 80}'),
  (6, 'bill', 522, '{}'),
  (7, 'draft', 522, '{}'),
  (8, 'remove', 523, '{}'),
  (9, 'invoice', 0, '{}')) as a(step, op, n, more);
create temporary table people (n int primary key, who text, answer text);
insert into people values
  (2, 'somebody who only reads the finances', 'P0001 admins may not issue invoices here'),
  (3, 'a member without rights', 'P0001 admins may not issue invoices here'),
  (4, 'the owner of another business', 'P0001 not a member'),
  (9, 'the owner', 'done');
create temporary table rights (n int, step int, got text);
do $$
declare r record;
begin
  for r in select p.n, a.* from people p, asks a order by p.n, a.step loop
    perform pg_temp.act_as(case r.n when 9 then 1 else r.n end);
    insert into rights values (r.n, r.step, regexp_replace(pg_temp.got(r.op, r.data), '^\{.*', 'done'));
  end loop;
end $$;
-- add and remove are also a member's, with a right of its own: who has neither is told of that one
select is(r.got, case when a.op in ('add', 'remove') and p.answer like 'P0001 %' then 'DKN01 {"reason": "right"}' else p.answer end, a.op || ' asked by ' || p.who) from rights r join people p using (n) join asks a using (step) order by n, step;

select * from finish();
rollback;
