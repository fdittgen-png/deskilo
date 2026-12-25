-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The project book never doubles (1386). The same request sent again answers {"replayed": true} and changes nothing, also
-- after the project was changed or the entry was billed; other content under the same id, and an id that a row without a
-- request already has, are refused. An invoice asked for twice with one request id is one draft, answered as it stands now.
-- An amount has at most the decimals of the business's currency, and what cannot be filed is refused by its name. Read as
-- well: the customer and the category of another business, the function switched off, and an assistant, which may read but
-- write nothing. Rolled back.
begin;
select plan(89);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00001381' || lpad(n::text, 4, '0'))::uuid;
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
create function pg_temp.project(n int) returns public.freelance_projects language sql stable as $f$
  select * from public.freelance_projects where id = pg_temp.u(n)
$f$;
create function pg_temp.entry(n int) returns public.project_entries language sql stable as $f$
  select * from public.project_entries where id = pg_temp.u(n)
$f$;
-- a project and an entry as the app sends them, with what the case adds or changes
create function pg_temp.book(n int, more jsonb default '{}') returns jsonb language sql stable as $f$
  select jsonb_build_object('id', pg_temp.u(n), 'title', 'Website', 'customer', pg_temp.u(201), 'starts', '2026-01-05') || more
$f$;
create function pg_temp.work(n int, more jsonb default '{}', p int default 401) returns jsonb language sql stable as $f$
  select jsonb_build_object('id', pg_temp.u(n), 'project', pg_temp.u(p), 'kind', 'Time', 'label', 'Work ' || n,
    'day', '2026-03-10', 'minutes', 60, 'sell', 80) || more
$f$;
create function pg_temp.requests() returns int language sql volatile as $f$
  select count(*)::int from public.command_request where workspace_id = pg_temp.u(101)
$f$;
create function pg_temp.drafts() returns int language sql volatile as $f$
  select count(*)::int from public.standalone_invoice_drafts where workspace_id = pg_temp.u(101)
$f$;
-- the prices of the lines of an entry's draft, as the draft carries them
create function pg_temp.price(n int) returns text language sql volatile as $f$
  select string_agg(l ->> 'unit_price', ',' order by l ->> 'description')
    from public.standalone_invoice_drafts d, jsonb_array_elements(d.lines) l where d.id = (pg_temp.entry(n)).invoice
$f$;
create temporary table answers (step text primary key, got text);

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at) values
  (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'book1386@example.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Book 1386 euro', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"standaloneInvoicing": true, "purchases": true, "serviceCategories": true}'),
  (pg_temp.u(102), 'Book 1386 yen', 'FR', 'JPY', 'Asia/Tokyo', pg_temp.u(1), '{"standaloneInvoicing": true}'),
  (pg_temp.u(103), 'Book 1386 dinar', 'FR', 'TND', 'Africa/Tunis', pg_temp.u(1), '{"standaloneInvoicing": true, "serviceCategories": true}'),
  (pg_temp.u(104), 'Book 1386 off', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"standaloneInvoicing": false}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(100 + n), pg_temp.u(1), true, true, 'active', '2026-01-01' from generate_series(1, 4) n;
insert into public.service_categories (id, workspace_id, code, label, sort_order) values
  (pg_temp.u(303), pg_temp.u(103), 'audit', 'Audit', 10);
insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u(601), pg_temp.u(101), '1', 'Studio Nord');
-- rows made before the requests were kept: a project of each business, and a yen price with a decimal
insert into public.freelance_projects (id, workspace_id, customer, title, starts) values
  (pg_temp.u(401), pg_temp.u(101), pg_temp.u(201), 'Older', '2026-01-05'),
  (pg_temp.u(402), pg_temp.u(102), pg_temp.u(202), 'Tokyo', '2026-01-05'),
  (pg_temp.u(403), pg_temp.u(103), pg_temp.u(203), 'Tunis', '2026-01-05'),
  (pg_temp.u(404), pg_temp.u(101), pg_temp.u(201), 'Second', '2026-01-05');
insert into public.project_entries (id, workspace_id, project, kind, label, day, minutes, sell) values
  (pg_temp.u(500), pg_temp.u(101), pg_temp.u(404), 'Sale', 'Older sale', '2026-03-01', 1, 10),
  (pg_temp.u(550), pg_temp.u(102), pg_temp.u(402), 'Sale', 'A older', '2026-03-01', 1, 100.50);
do $$ begin perform pg_temp.act_as(1); end $$;

-- ── a project created twice is one project ──
do $$ begin
  insert into answers values ('create', pg_temp.got(101, 'create', pg_temp.book(411)));
  insert into answers values ('create again', pg_temp.got(101, 'create', pg_temp.book(411)));
  perform pg_temp.got(101, 'update', pg_temp.book(411, '{"title": "Renamed", "budget": 500}'));
  insert into answers values ('create after a change', pg_temp.got(101, 'create', pg_temp.book(411)));
  insert into answers values ('create other', pg_temp.got(101, 'create', pg_temp.book(411, '{"title": "Another"}')));
end $$;
select is((select got from answers where step = 'create'), '{}', 'the first request creates the project');
select is((select got from answers where step = 'create again'), '{"replayed": true}', 'the same request again is answered as done');
select is((select got from answers where step = 'create after a change'), '{"replayed": true}', 'also after the project was changed');
select ok((pg_temp.project(411)).title = 'Renamed' and (pg_temp.project(411)).budget = 500, 'and the change stays');
select is((select got from answers where step = 'create other'), 'DKG30 this request id already holds another request',
  'another title under the same id is refused');
select is(pg_temp.got(101, 'create', pg_temp.book(401)), 'DKG30 this id already holds another project',
  'the id of a project made before is refused');
select is(pg_temp.got(101, 'create', pg_temp.book(402)), 'DKG30 this id already holds another project',
  'and so is the id of a project of another business');

-- ── an entry added twice is one entry ──
do $$ begin
  insert into answers values ('add', pg_temp.got(101, 'add', pg_temp.work(501)));
  insert into answers values ('add again', pg_temp.got(101, 'add', pg_temp.work(501)));
  perform pg_temp.got(101, 'bill', pg_temp.work(501));
  insert into answers values ('add after the bill', pg_temp.got(101, 'add', pg_temp.work(501)) || ' ' || pg_temp.drafts());
  insert into answers values ('add other', pg_temp.got(101, 'add', pg_temp.work(501, '{"minutes": 90}')));
end $$;
select is((select got from answers where step = 'add'), '{}', 'the first request files the entry');
select is((select got from answers where step = 'add again'), '{"replayed": true}', 'the same request again is answered as done');
select is((select got from answers where step = 'add after the bill'), '{"replayed": true} 1', 'also after the entry was billed');
select ok((pg_temp.entry(501)).invoice is not null and (pg_temp.entry(501)).minutes = 60, 'and the entry keeps its draft');
select is(pg_temp.price(501), '80.00', 'which carries the price with the euro''s two decimals');
select is((select got from answers where step = 'add other'), 'DKG30 this request id already holds another request',
  'other minutes under the same id are refused');
select is(pg_temp.got(101, 'add', pg_temp.work(500)), 'DKG30 this id already holds another entry', 'the id of an entry made before is refused');
select is(pg_temp.got(101, 'add', pg_temp.work(550)), 'DKG30 this id already holds another entry',
  'and so is the id of an entry of another business');

-- ── an event converted twice is one time ──
create function pg_temp.talk() returns jsonb language sql stable as $f$
  select pg_temp.work(502, '{"kind": "Event", "sell": null, "at_time": "2026-03-10T09:00:00+01:00"}')
$f$;
do $$ begin
  perform pg_temp.got(101, 'add', pg_temp.talk());
  insert into answers values ('convert', pg_temp.got(101, 'convert', pg_temp.work(502)));
  insert into answers values ('convert again', pg_temp.got(101, 'convert', pg_temp.work(502)));
  insert into answers values ('convert other', pg_temp.got(101, 'convert', pg_temp.work(502, '{"minutes": 30}')));
  insert into answers values ('add of the event again', pg_temp.got(101, 'add', pg_temp.talk()));
end $$;
select is((select got from answers where step = 'convert'), '{}', 'the event keeps its id when it becomes time');
select is((select got from answers where step = 'convert again'), '{"replayed": true}', 'the same request again is answered as done');
select is((select got from answers where step = 'convert other'), 'DK409 {"reason": "event_changed"}',
  'somebody who converts it with other values is told that it changed');
select is((select got from answers where step = 'add of the event again'), '{"replayed": true}', 'the event''s own request, late, is answered as done');
select ok((pg_temp.entry(502)).kind = 'Time' and (pg_temp.entry(502)).minutes = 60, 'and the time stays');

-- ── an entry removed twice is gone ──
do $$ begin
  insert into answers values ('remove', pg_temp.got(101, 'remove', pg_temp.work(502)));
  insert into answers values ('remove again', pg_temp.got(101, 'remove', pg_temp.work(502)));
end $$;
select is((select got from answers where step = 'remove'), '{}', 'the entry is taken out');
select is((select got from answers where step = 'remove again'), '{"replayed": true}', 'taken out already is answered as done');
select is(pg_temp.got(101, 'remove', pg_temp.work(500)), '{"replayed": true}', 'an entry of another project is not this project''s');
select ok((pg_temp.entry(500)).id is not null, 'and stays where it is');
select is(left(pg_temp.got(101, 'remove', pg_temp.work(501, '{}', 499)), 5), 'P0002', 'an unknown project is not found, as before');

-- ── an invoice asked for twice with one request id is one draft ──
create function pg_temp.invoice(p int, request int) returns text language sql as $f$
  select pg_temp.got(101, 'invoice', jsonb_build_object('project', pg_temp.u(p), 'request_id', pg_temp.u(request)))
$f$;
do $$ begin
  insert into answers values ('invoice', pg_temp.invoice(404, 901));
  perform public.save_standalone_invoice_draft_v1(pg_temp.u(101), d.id, 1, d.subject_member_id, d.service_date, null, 'PO 7', '', d.lines)
    from public.standalone_invoice_drafts d where d.id = (pg_temp.entry(500)).invoice;
  insert into answers values ('invoice again', pg_temp.invoice(404, 901));
  insert into answers values ('drafts', pg_temp.drafts());
end $$;
select ok((select not got::jsonb ? 'replayed' and got::jsonb ->> 'draft_id' = (pg_temp.entry(500)).invoice::text and got::jsonb ->> 'revision' = '1'
  from answers where step = 'invoice'), 'the first request answers the draft it made');
select ok((select got::jsonb -> 'replayed' = 'true' and got::jsonb ->> 'draft_id' = (pg_temp.entry(500)).invoice::text
  and got::jsonb ->> 'revision' = '2' and got::jsonb ->> 'reference' = 'PO 7'
  from answers where step = 'invoice again'), 'the same request again answers that draft as it stands now');
select is((select got from answers where step = 'drafts'), '2', 'and makes no second one');
select is(pg_temp.invoice(401, 901), 'DKG30 this request id already holds another request', 'the request id of another project is refused');
select is(pg_temp.got(101, 'invoice', jsonb_build_object('project', pg_temp.u(404))),
  'DKG11 {"field": "entries", "reason": "none_open"}', 'without a request id nothing open is refused, as before');
select is(pg_temp.invoice(404, 902), 'DKG11 {"field": "entries", "reason": "none_open"}', 'and with a new one as well');
do $$
declare gone uuid := (pg_temp.entry(500)).invoice;
begin
  update public.project_entries set invoice = null where id = pg_temp.u(500);
  delete from public.standalone_invoice_drafts where id = gone;
  insert into answers values ('invoice of a gone draft', pg_temp.invoice(404, 901) || ' ' || pg_temp.drafts());
end $$;
select is((select got from answers where step = 'invoice of a gone draft'), 'DKG11 {"field": "draft", "reason": "unknown"} 1',
  'a request whose draft is gone says so and makes no second one');

-- ── amounts follow the currency ──
create temporary table amounts (n int primary key, w int, op text, data jsonb, answer text, name text);
insert into amounts values
  (1, 102, 'create', pg_temp.book(421, jsonb_build_object('customer', pg_temp.u(202), 'budget', 1000.5)),
   'DKG11 {"field": "budget", "digits": 0, "reason": "precision"}', 'half a yen is refused'),
  (2, 102, 'create', pg_temp.book(421, jsonb_build_object('customer', pg_temp.u(202)) || '{"budget": 100.0}'), '{}', '100.0 yen is a whole amount'),
  (3, 102, 'update', pg_temp.book(421, jsonb_build_object('customer', pg_temp.u(202), 'budget', 0.5)),
   'DKG11 {"field": "budget", "digits": 0, "reason": "precision"}', 'a change to half a yen is refused'),
  (4, 102, 'add', pg_temp.work(551, '{"kind": "Sale", "label": "B new", "sell": 1000.5}', 402),
   'DKG11 {"field": "sell", "digits": 0, "reason": "precision"}', 'a yen price with a decimal is refused'),
  (5, 102, 'add', pg_temp.work(551, '{"kind": "Sale", "label": "B new", "sell": 1000}', 402), '{}', 'a whole yen price is filed'),
  (6, 103, 'create', pg_temp.book(431, jsonb_build_object('customer', pg_temp.u(203), 'budget', 1200.125)), '{}', 'a dinar budget has three decimals'),
  (7, 103, 'create', pg_temp.book(432, jsonb_build_object('customer', pg_temp.u(203), 'budget', 1200.1255)),
   'DKG11 {"field": "budget", "digits": 3, "reason": "precision"}', 'and not four'),
  (8, 103, 'add', pg_temp.work(561, '{"sell": 1.25}', 403), '{}', 'a dinar price is filed'),
  (9, 101, 'add', pg_temp.work(503, jsonb_build_object('supplier', pg_temp.u(601), 'cost', 40.125)),
   'DKG11 {"field": "cost", "digits": 2, "reason": "precision"}', 'a euro cost with VAT has two decimals'),
  (10, 101, 'add', pg_temp.work(503, jsonb_build_object('supplier', pg_temp.u(601), 'cost_net', 40.125)),
   'DKG11 {"field": "cost_net", "digits": 2, "reason": "precision"}', 'and so has one before VAT'),
  (11, 101, 'convert', pg_temp.work(504, '{"sell": 80.125}'), 'DKG11 {"field": "sell", "digits": 2, "reason": "precision"}',
   'an event is not converted at such a price');
do $$ begin perform pg_temp.got(101, 'add', pg_temp.talk() || jsonb_build_object('id', pg_temp.u(504))); end $$;
select is(pg_temp.got(w, op, data), answer, name) from amounts order by n;
select ok((pg_temp.project(431)).budget = 1200.125 and (pg_temp.entry(504)).kind = 'Event', 'the dinar keeps its three decimals, the event is still there');
do $$ begin
  perform pg_temp.got(102, 'invoice', jsonb_build_object('project', pg_temp.u(402)));
  perform pg_temp.got(103, 'bill', pg_temp.work(561, '{}', 403));
end $$;
select is(pg_temp.price(551), '100.5,1000', 'a yen draft carries whole prices, and what an older row holds beyond them');
select is(pg_temp.price(561), '1.250', 'a dinar draft carries three decimals');

-- ── what was typed is refused by its name ──
create temporary table typed (n int primary key, op text, data jsonb, answer text, name text);
insert into typed values
  (1, 'create', pg_temp.book(441, '{"title": " "}'), 'DKG11 {"field": "title", "reason": "missing"}', 'a project without a title'),
  (2, 'create', pg_temp.book(441, jsonb_build_object('title', repeat('é', 91))), 'DKG11 {"field": "title", "reason": "too_long"}', 'a title of 91 letters'),
  (3, 'create', pg_temp.book(441, jsonb_build_object('category', repeat('é', 61))), 'DKG11 {"field": "category", "reason": "too_long"}', 'a category of 61 letters'),
  (4, 'create', pg_temp.book(441, '{"ends": "2026-01-04"}'), 'DKG11 {"field": "ends", "reason": "before_start"}', 'an end before the start'),
  (5, 'create', pg_temp.book(441, '{"hours": 0}'), 'DKG11 {"field": "hours", "reason": "not_positive"}', 'no hours'),
  (6, 'create', pg_temp.book(441, '{"budget": 0}'), 'DKG11 {"field": "budget", "reason": "not_positive"}', 'a budget of nothing'),
  (7, 'create', pg_temp.book(441, jsonb_build_object('customer', pg_temp.u(202))), 'DKI01 unknown_subject', 'a customer of another business'),
  (8, 'create', pg_temp.book(441, jsonb_build_object('category_id', pg_temp.u(303))), 'DKX04 service_category_unknown', 'a category of another business'),
  (9, 'create', pg_temp.book(441) - 'id', 'DKG11 {"field": "id", "reason": "missing"}', 'a project without an id'),
  (10, 'update', pg_temp.book(411, '{"title": ""}'), 'DKG11 {"field": "title", "reason": "missing"}', 'a change that takes the title away'),
  (11, 'add', pg_temp.work(511, '{"label": null}'), 'DKG11 {"field": "label", "reason": "missing"}', 'an entry without a label'),
  (12, 'add', pg_temp.work(511, jsonb_build_object('label', repeat('é', 181))), 'DKG11 {"field": "label", "reason": "too_long"}', 'a label of 181 letters'),
  (13, 'add', pg_temp.work(511, '{"kind": "Meal"}'), 'DKG11 {"field": "kind", "reason": "unknown"}', 'a kind nobody knows'),
  (14, 'add', pg_temp.work(511, '{"minutes": 0}'), 'DKG11 {"field": "minutes", "reason": "not_positive"}', 'no minutes'),
  (15, 'add', pg_temp.work(511, '{"sell": 0}'), 'DKG11 {"field": "sell", "reason": "not_positive"}', 'a price of nothing'),
  (16, 'add', pg_temp.work(511, '{"cost": -1}'), 'DKG11 {"field": "cost", "reason": "not_positive"}', 'a cost below nothing'),
  (17, 'add', pg_temp.work(511, '{"cost_net": 0}'), 'DKG11 {"field": "cost_net", "reason": "not_positive"}', 'a cost before VAT of nothing'),
  (18, 'add', pg_temp.work(511) - 'id', 'DKG11 {"field": "id", "reason": "missing"}', 'an entry without an id'),
  (19, 'convert', pg_temp.work(511) - 'id', 'DKG11 {"field": "id", "reason": "missing"}', 'a conversion without an id'),
  (20, 'remove', pg_temp.work(511) - 'id', 'DKG11 {"field": "id", "reason": "missing"}', 'a removal without an id'),
  (21, 'create', pg_temp.book(441) - 'starts', 'DKG11 {"field": "starts", "reason": "missing"}', 'a project without a start'),
  (22, 'create', pg_temp.book(441, '{"hours": 0.004}'), 'DKG11 {"field": "hours", "reason": "not_positive"}', 'hours that round to nothing'),
  (23, 'create', pg_temp.book(441, '{"budget": 1000000000000}'), 'DKG11 {"field": "budget", "reason": "too_large"}', 'a budget beyond what the book holds'),
  (24, 'add', pg_temp.work(511) - 'day', 'DKG11 {"field": "day", "reason": "missing"}', 'an entry without a day'),
  (25, 'add', pg_temp.work(511) - 'minutes', 'DKG11 {"field": "minutes", "reason": "missing"}', 'an entry without minutes'),
  (26, 'add', pg_temp.work(511, '{"minutes": 525601}'), 'DKG11 {"field": "minutes", "reason": "too_large"}', 'more minutes than a year has'),
  (27, 'add', pg_temp.work(511) - 'sell', 'DKG11 {"field": "sell", "reason": "missing"}', 'time without a price'),
  (28, 'add', pg_temp.work(511, '{"sell": 10000000000}'), 'DKG11 {"field": "sell", "reason": "too_large"}', 'a price beyond what the book holds'),
  (29, 'add', pg_temp.work(511, '{"kind": "Purchase"}'), 'DKG11 {"field": "supplier", "reason": "missing"}', 'a purchase without a supplier'),
  (30, 'add', pg_temp.work(511, '{"kind": "Partner", "sell": null}'), 'DKG11 {"field": "supplier", "reason": "missing"}', 'a partner who is nobody');
do $$ begin insert into answers values ('requests before', pg_temp.requests()); end $$;
select is(pg_temp.got(101, op, data), answer, name || ' is refused by name') from typed order by n;
select is(pg_temp.requests()::text, (select got from answers where step = 'requests before'), 'a refused request leaves no record');
select is(pg_temp.got(101, 'create', pg_temp.book(441, jsonb_build_object('title', repeat('é', 90), 'category', repeat('é', 60)))), '{}',
  'so the corrected one goes through under the same id: 90 letters and a category of 60 are filed');

-- ── the function switched off, and an assistant ──
select is(pg_temp.got(104, op, pg_temp.book(451)), 'DKN01 {"reason": "feature"}', op || ' is refused while the function is off')
  from unnest(array['list', 'create']) op;
do $$ begin perform pg_temp.act_as(1, '{"client_id": "assistant"}'); end $$;
select is(pg_temp.got(101, op, pg_temp.book(411) || pg_temp.work(504)), 'DKN01 not allowed', 'an assistant may not ask for ' || op)
  from unnest(array['create', 'update', 'add', 'convert', 'bill', 'remove', 'invoice']) op;
select ok(pg_temp.got(101, 'list', '{}') like '{%', 'it reads the book as before');
select ok((select bool_and(not has_function_privilege(r, f, 'execute')) from unnest(array['anon', 'authenticated']) r,
  unnest(array['public.project_fields_check(uuid, text, jsonb)', 'public.project_draft_answer(uuid, uuid)']) f), 'no client calls the two inner functions');

select * from finish();
rollback;
