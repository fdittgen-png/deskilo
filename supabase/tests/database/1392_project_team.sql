-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Who is on a project's team, and who does what by when. Time and an event name the member who does them: the caller when
-- nothing is sent, so an app of the last release goes on as before. A partner row names a supplier or a member, one of
-- the two. An event may have no hour, is assigned, done and opened again, each safe to send twice, and somebody who
-- assigns on an older state is told so. What names nobody of the business is refused by its name; who left stays where
-- they are named. The personal calendar's own work is what names the person. None of it gives anybody a right, an
-- account, an invitation or a message. Rolled back.
begin;
select plan(162);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00001390' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.act_as(n int, more jsonb default '{}') returns void language sql as $f$
  select set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated') || more)::text, true);
$f$;
-- what the operation answers, or the code and the detail (without one, the sentence) of its refusal
create function pg_temp.got(op text, data jsonb) returns text language plpgsql as $f$
declare
  sentence text;
  detail text;
begin
  return public.project_work_v1(pg_temp.u(101), op, data)::text;
exception when others then
  get stacked diagnostics sentence = message_text, detail = pg_exception_detail;
  return sqlstate || ' ' || coalesce(nullif(detail, ''), sentence);
end
$f$;
-- an entry of project 401 as the app of the last release sends it, with what the case adds or changes
create function pg_temp.work(n int, kind text, more jsonb default '{}') returns jsonb language sql stable as $f$
  select jsonb_strip_nulls(jsonb_build_object('id', pg_temp.u(n), 'project', pg_temp.u(401), 'kind', kind, 'label', 'Work ' || n, 'day', '2026-03-10',
    'minutes', 60, 'sell', case when kind in ('Time', 'Sale') then 80 end)) || more
$f$;
-- the same with a member as its worker
create function pg_temp.by(m int, more jsonb default '{}') returns jsonb language sql immutable as $f$
  select jsonb_build_object('worker', pg_temp.u(m)) || more
$f$;
-- what assign, done and reopen are sent
create function pg_temp.event(n int, more jsonb default '{}') returns jsonb language sql immutable as $f$
  select jsonb_build_object('project', pg_temp.u(401), 'id', pg_temp.u(n)) || more
$f$;
-- kind, worker and day done of an entry as it stands
create function pg_temp.stands(n int) returns text language sql volatile as $f$
  select concat_ws(' ', kind, coalesce(right(worker::text, 3), 'nobody'), done_on) from public.project_entries where id = pg_temp.u(n)
$f$;
create function pg_temp.next(n int) returns jsonb language sql volatile as $f$
  select public.project_work_v1(pg_temp.u(101), 'overview', jsonb_build_object('project', pg_temp.u(n))) -> 'next'
$f$;
-- which of the entries are a person's own on their calendar, and take their time
create function pg_temp.own(n int, variadic entries int[]) returns text language sql volatile as $f$
  select string_agg(k::text, ' ' order by k) filter (where public.me_own_work(pg_temp.u(n), 'project:' || pg_temp.u(k))) || ' / '
      || string_agg(k::text, ' ' order by k) filter (where public.me_takes_time(pg_temp.u(n), jsonb_build_object('kind', 'project', 'key', 'project:' || pg_temp.u(k))))
    from unnest(entries) k
$f$;
-- the entries a person's calendar shows in March 2026
create function pg_temp.shown(n int) returns text language sql volatile as $f$
  select string_agg(right(i ->> 'key', 3) || case when (i ->> 'all_day')::boolean then ' all day' else '' end, ', ' order by i ->> 'key')
    from jsonb_array_elements(public.me_calendar_page(pg_temp.u(n), '2026-03-01', '2026-04-01', null, null, 500) -> 'items') i where i ->> 'state' = 'entry'
$f$;
-- everybody the business knows, what they may do, and what they were told
create function pg_temp.people() returns text language sql volatile as $f$
  select concat_ws(' ', (select count(*) from auth.users), (select md5(string_agg(m::text, '' order by m.id)) from public.members m),
    (select count(*) from public.invitations), (select count(*) from public.events),
    (select md5(string_agg(w.role_permissions::text, '' order by w.id)) from public.workspaces w))
$f$;
create temporary table answers (step text primary key, got text);

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'team1392-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 9) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Team 1392', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"standaloneInvoicing": true, "purchases": true}',
   '{"co_owner": ["issueInvoices"], "admin": ["viewFinances"]}'),
  (pg_temp.u(102), 'Elsewhere 1392', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(8), '{"standaloneInvoicing": true, "purchases": true}', '{}');
-- 201 the owner, 202 bills and buys nothing, 203 on the team, 204 left, 205 a kiosk, 206 sees the finances, 207 on another
-- team, 208 another business, 209 leaves later, 210 a customer
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, co_owner, is_kiosk, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'none', false, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active', false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'none', false, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'none', false, 'exited', '2026-01-01'),
  (pg_temp.u(205), pg_temp.u(101), pg_temp.u(5), false, false, 'none', true, 'active', '2026-01-01'),
  (pg_temp.u(206), pg_temp.u(101), pg_temp.u(6), false, true, 'none', false, 'active', '2026-01-01'),
  (pg_temp.u(207), pg_temp.u(101), pg_temp.u(7), false, false, 'none', false, 'active', '2026-01-01'),
  (pg_temp.u(208), pg_temp.u(102), pg_temp.u(8), true, true, 'none', false, 'active', '2026-01-01'),
  (pg_temp.u(209), pg_temp.u(101), pg_temp.u(9), false, false, 'none', false, 'active', '2026-01-01'),
  (pg_temp.u(210), pg_temp.u(101), null, false, false, 'none', false, 'customer', '2026-01-01');
insert into public.suppliers (id, workspace_id, supplier_number, name, status) values
  (pg_temp.u(601), pg_temp.u(101), 'S1', 'Lumen', 'active'), (pg_temp.u(602), pg_temp.u(101), 'S2', 'Lumen', 'active'),
  (pg_temp.u(603), pg_temp.u(101), 'S3', 'Former', 'archived');
insert into public.freelance_projects (id, workspace_id, customer, title, starts) values
  (pg_temp.u(401), pg_temp.u(101), pg_temp.u(210), 'House extension', '2026-01-05'),
  (pg_temp.u(402), pg_temp.u(101), pg_temp.u(210), 'Fit-out', '2026-01-05');

-- ── what stood before: time and events get the member who recorded them ──
alter table public.project_entries disable trigger zz_system_columns_stamp;
insert into public.project_entries (id, workspace_id, company_id, project, kind, label, supplier, day, at_time, minutes, sell, cost,
                                    created_by_user, modified_by_user, created_datetime, modified_datetime)
select pg_temp.u(n), pg_temp.u(101), pg_temp.u(101), pg_temp.u(401), kind, 'Old ' || n, pg_temp.u(supplier), '2026-02-10', '2026-02-10 10:00+01', 60,
       case when kind in ('Time', 'Sale') then 80 end, case when kind = 'Time' and supplier is not null then 50 end, pg_temp.u(who), pg_temp.u(who), '2026-02-10', '2026-02-11'
  from (values (501, 'Time', 2, null), (502, 'Event', 1, null), (503, 'Time', 4, null), (504, 'Event', 5, null), (505, 'Time', 8, null),
    (506, 'Partner', 2, 601), (507, 'Sale', 2, null), (508, 'Time', null, null), (509, 'Time', 2, 601)) c(n, kind, who, supplier);
insert into answers select 'old rows', md5(string_agg((to_jsonb(e) - 'worker')::text, '' order by id)) from public.project_entries e;
-- the statement of the migration
update public.project_entries e set worker = m.id from public.members m
 where m.workspace_id = e.workspace_id and m.user_id = e.created_by_user and m.status = 'active' and not m.is_kiosk
   and e.kind in ('Time', 'Event') and e.supplier is null and e.worker is null;
alter table public.project_entries enable trigger zz_system_columns_stamp;
select is(pg_temp.stands(n), stands, 'recorded before: ' || what)
  from (values (501, 'Time 202', 'time is its writer''s'), (502, 'Event 201', 'so is an event'), (503, 'Time nobody', 'not of a member who left'),
    (504, 'Event nobody', 'not of a kiosk'), (505, 'Time nobody', 'not of an account of another business'), (506, 'Partner nobody', 'a partner row stays'),
    (507, 'Sale nobody', 'a sale is nobody''s work'), (508, 'Time nobody', 'what no account recorded stays'),
    (509, 'Time nobody', 'what a supplier did is no member''s work')) c(n, stands, what) order by n;
select is((select md5(string_agg((to_jsonb(e) - 'worker')::text, '' order by id)) from public.project_entries e),
  (select got from answers where step = 'old rows'), 'nothing else of a row changes, its stamps neither');

-- ── who does it: the caller, the one who is sent, or nobody ──
do $$ begin perform pg_temp.act_as(2); insert into answers values ('people', pg_temp.people()); end $$;
select is(pg_temp.got('add', sent), '{}', what || ' is filed') from (values
  (1, pg_temp.work(511, 'Time'), 'time without a worker'),
  (2, pg_temp.work(512, 'Event', '{"at_time": "2026-03-10T09:00:00+01:00"}'), 'an event without a worker'),
  (3, pg_temp.work(513, 'Event', '{"at_time": "2026-03-10T10:00:00+01:00", "worker": null}'), 'an event for nobody yet'),
  (4, pg_temp.work(514, 'Time', pg_temp.by(203)), 'the time of a colleague'),
  (5, pg_temp.work(515, 'Event', pg_temp.by(203)), 'an event of a day, for a colleague'),
  (6, pg_temp.work(516, 'Partner', pg_temp.by(203)), 'a colleague on the team, by somebody who may not buy,'),
  (7, pg_temp.work(517, 'Sale', '{"worker": null}'), 'a sale'),
  (8, pg_temp.work(518, 'Event', pg_temp.by(209)), 'an event for somebody who leaves later'),
  (9, pg_temp.work(519, 'Partner', pg_temp.by(209)), 'their place on the team')) c(o, sent, what) order by o;
select is((select string_agg(pg_temp.stands(n), ', ' order by n) from generate_series(511, 519) n),
  'Time 202, Event 202, Event nobody, Time 203, Event 203, Partner 203, Sale nobody, Event 209, Partner 209', 'each names whom it was filed for');
select is((select got from answers where step = 'people'), pg_temp.people(), 'a member on the team is no account, no invitation, no right and no event');
select is(pg_temp.got('add', pg_temp.work(511, 'Time')), '{"replayed": true}', 'the same request again is there once');
create function pg_temp.listed(n int) returns jsonb language sql volatile as $f$
  select x from jsonb_array_elements(public.project_work_v1(pg_temp.u(101), 'list', '{}') -> 'entries') x where x ->> 'id' = pg_temp.u(n)::text
$f$;
select ok(pg_temp.listed(511) @> pg_temp.work(511, 'Time'), 'an entry filed the old way reads as it was sent');
select is((select string_agg(k, ' ' order by k collate "C") from jsonb_object_keys(pg_temp.listed(511)) k),
  'at_time billable company_id created_by_user created_datetime day done_on id invoice item kind label minutes modified_by_user modified_datetime place project quantity sell sell_gross site_id state unit variant worker workspace_id',
  'and carries what it carried, with the worker and the day done, how far it is and what was sold');

-- ── what names nobody of the business, or the wrong thing, is refused by its name ──
do $$ begin perform pg_temp.act_as(1); end $$;
select is(pg_temp.got('add', pg_temp.work(541, kind, pg_temp.by(n))), 'DKG11 {"field": "worker", "reason": "unknown"}', kind || ': ' || who || ' does no work here')
  from unnest(array['Time', 'Event', 'Partner']) kind, (values (208, 'a member of another business'), (204, 'who left'), (205, 'a kiosk'), (210, 'a customer')) c(n, who);
select is(pg_temp.got('add', sent), 'DKG11 ' || detail, what || ' is refused') from (values
  (1, pg_temp.work(541, 'Time', '{"worker": null}'), '{"field": "worker", "reason": "missing"}', 'time of nobody'),
  (2, pg_temp.work(541, 'Partner', pg_temp.by(203, jsonb_build_object('supplier', pg_temp.u(601)))), '{"field": "worker", "reason": "not_both"}', 'a partner who is a supplier and a member'),
  (3, pg_temp.work(541, 'Partner'), '{"field": "supplier", "reason": "missing"}', 'a partner who is neither'),
  (7, pg_temp.work(541, 'Time', pg_temp.by(203, jsonb_build_object('supplier', pg_temp.u(601), 'cost', 50))), '{"field": "worker", "reason": "not_both"}', 'the time of a supplier and a member'),
  (4, pg_temp.work(541, 'Sale', pg_temp.by(203)), '{"field": "worker", "reason": "unexpected"}', 'a sale with a worker'),
  (5, pg_temp.work(541, 'Purchase', pg_temp.by(203, jsonb_build_object('supplier', pg_temp.u(601), 'cost', 50))), '{"field": "worker", "reason": "unexpected"}', 'a purchase with a worker'),
  (6, pg_temp.work(541, 'Partner', jsonb_build_object('supplier', pg_temp.u(603))), '{"field": "supplier", "reason": "unknown"}', 'an archived supplier')) c(o, sent, detail, what) order by o;
select throws_ok(format('insert into public.project_entries (id, workspace_id, project, kind, label, day, minutes, sell, supplier, cost, worker, done_on)
    values (%L, %L, %L, %L, ''x'', ''2026-03-10'', 60, %L, %L, %L, %L, %L)', pg_temp.u(541), pg_temp.u(101), pg_temp.u(401), kind, sell, pg_temp.u(supplier), cost, pg_temp.u(worker), done),
  code, null, 'the table itself holds no ' || what) from (values
  ('Partner', null, 601, null, 203, null, '23514', 'partner with both'), ('Time', 80, 601, 50, 203, null, '23514', 'time with both'), ('Partner', null, null, null, null, null, '23514', 'partner with neither'),
  ('Sale', 80, null, null, 203, null, '23514', 'sale with a worker'), ('Purchase', null, 601, 50, 203, null, '23514', 'purchase with a worker'),
  ('Purchase', null, null, null, null, null, '23514', 'purchase without a supplier'), ('Time', 80, null, null, 203, '2026-03-10', '23514', 'time that is done'),
  ('Time', 80, null, null, 208, null, '23503', 'worker of another business')) c(kind, sell, supplier, cost, worker, done, code, what);
do $$ begin update answers set got = pg_temp.people() where step = 'people'; end $$;
select is(pg_temp.got('add', pg_temp.work(n, kind, jsonb_build_object('supplier', pg_temp.u(supplier)) || more)), '{}', what || ' is filed') from (values
  (521, 'Partner', 601, '{}'::jsonb, 'a supplier on the team'), (522, 'Partner', 602, '{}', 'another of the same name'),
  (523, 'Purchase', 601, '{"cost": 50}', 'a purchase'), (524, 'Time', 601, '{"cost": 50}', 'the time of a supplier')) c(n, kind, supplier, more, what);
select is(pg_temp.stands(524), 'Time nobody', 'which is not the time of whoever files it');
select is((select string_agg(right(supplier::text, 3), ' ' order by id) from public.project_entries where id in (pg_temp.u(521), pg_temp.u(522))), '601 602',
  'two suppliers of one name are two partners');
select is(pg_temp.people(), (select got from answers where step = 'people'), 'a supplier on the team is no account, no invitation, no right and no event');

-- ── who left stays where they are named, and is named nowhere anew ──
update public.members set status = 'exited' where id = pg_temp.u(209);
select is(pg_temp.stands(518) || ', ' || pg_temp.stands(519), 'Event 209, Partner 209', 'who left stays on what names them');
select is(pg_temp.got('assign', pg_temp.event(513, pg_temp.by(209))), 'DKG11 {"field": "worker", "reason": "unknown"}', 'an event is not given to who left');
select is(pg_temp.got('assign', pg_temp.event(518, pg_temp.by(209))), '{"replayed": true}', 'the one they have stays theirs');
select is(pg_temp.got('convert', pg_temp.work(518, 'Time')), '{}', 'their event becomes time');
select is(pg_temp.stands(518), 'Time 209', 'which is theirs too');

-- ── an event is given to somebody ──
do $$ begin insert into answers select 'revision', revision from public.freelance_projects where id = pg_temp.u(401); end $$;
select is(pg_temp.got('assign', pg_temp.event(512, pg_temp.by(203, jsonb_build_object('expected_worker', pg_temp.u(202))))), '{}', 'the first one gives the event to a colleague');
do $$ begin perform pg_temp.act_as(2); end $$;
select is(pg_temp.got('assign', pg_temp.event(512, pg_temp.by(201, jsonb_build_object('expected_worker', pg_temp.u(202))))), 'DK409 {"reason": "event_changed"}',
  'the second, who read the older state, is told that it changed');
select is(pg_temp.got('assign', pg_temp.event(512, pg_temp.by(203, jsonb_build_object('expected_worker', pg_temp.u(202))))), '{"replayed": true}', 'the same request again changes nothing');
select is(pg_temp.stands(512), 'Event 203', 'the first one stands');
select is(pg_temp.got('assign', pg_temp.event(512, pg_temp.by(201))), '{}', 'who names no older state is not measured by it');
select is(pg_temp.got('assign', pg_temp.event(512, '{"worker": null}')), '{}', 'an event is taken from everybody');
select is(pg_temp.got('assign', pg_temp.event(512, '{"worker": null}')), '{"replayed": true}', 'once');
select is(pg_temp.got('assign', pg_temp.event(512, pg_temp.by(202, '{"expected_worker": null}'))), '{}', 'nobody can be the state that was read');
select is(pg_temp.got('assign', pg_temp.event(512, pg_temp.by(201, '{"expected_worker": null}'))), 'DK409 {"reason": "event_changed"}', 'which is older now');
select is(pg_temp.got('assign', pg_temp.event(512)), 'DKG11 {"field": "worker", "reason": "missing"}', 'an assignment that says nobody by leaving it out is refused');
select is(pg_temp.got('assign', pg_temp.event(512, pg_temp.by(n))), 'DKG11 {"field": "worker", "reason": "unknown"}', 'no event for ' || who)
  from (values (208, 'a member of another business'), (204, 'who left'), (205, 'a kiosk'), (210, 'a customer')) c(n, who);
select is(pg_temp.stands(512), 'Event 202', 'a refused assignment changes nothing');

-- ── an event is done, and opened again ──
select is(pg_temp.got('done', pg_temp.event(512, jsonb_build_object('day', public.workspace_today(pg_temp.u(101)) + 1))),
  'DKG11 {"field": "day", "reason": "in_future"}', 'nothing is done tomorrow');
select is(pg_temp.stands(512), 'Event 202', 'it stays open');
select is(pg_temp.got('done', pg_temp.event(512)), '{}', 'an event is done');
select is(pg_temp.stands(512), 'Event 202 ' || public.workspace_today(pg_temp.u(101)), 'today, when no day is sent');
select is(pg_temp.got('done', pg_temp.event(512, '{"day": "2026-03-11"}')), '{"replayed": true}', 'done again');
select is(pg_temp.stands(512), 'Event 202 ' || public.workspace_today(pg_temp.u(101)), 'the first day stays');
select is(pg_temp.got('assign', pg_temp.event(512, pg_temp.by(203))), 'DKG11 {"field": "id", "reason": "done"}', 'what is done is given to nobody else');
select is(pg_temp.got('assign', pg_temp.event(512, pg_temp.by(202))), '{"replayed": true}', 'the assignment that stands is only repeated');
select is(pg_temp.got('reopen', pg_temp.event(512)), '{}', 'it is opened again');
select is(pg_temp.stands(512), 'Event 202', 'and has no day');
select is(pg_temp.got('reopen', pg_temp.event(512)), '{"replayed": true}', 'opened once');
select is(pg_temp.got('done', pg_temp.event(512, '{"day": "2026-03-11"}')), '{}', 'done on the day that is sent');
select is(pg_temp.stands(512), 'Event 202 2026-03-11', 'which is kept');
select is((select revision::text from public.freelance_projects where id = pg_temp.u(401)), (select got from answers where step = 'revision'),
  'none of this raises the revision of the project');
do $$ begin perform pg_temp.act_as(1); end $$;
select is(pg_temp.got(op, pg_temp.event(n, pg_temp.by(203))), 'DKG11 {"field": "id", "reason": "not_an_event"}', op || ' is for an event, not for ' || what)
  from unnest(array['assign', 'done', 'reopen']) op, (values (511, 'time'), (517, 'a sale'), (521, 'a partner'), (523, 'a purchase')) c(n, what);
select is(pg_temp.got(op, pg_temp.event(599, pg_temp.by(203))), pg_temp.got('bill', pg_temp.event(599)), op || ' of an entry that is gone answers as bill does')
  from unnest(array['assign', 'done', 'reopen']) op;
select is(pg_temp.got('bill', pg_temp.event(599)), 'P0002 query returned no rows', 'which finds none');

-- ── the personal calendar: only what names the person is their own ──
select is(pg_temp.own(1, 501, 502, 506, 511, 512, 513, 514, 515, 516, 517, 521), '502 / 502', 'the owner''s own work is what names the owner');
select is(pg_temp.own(2, 501, 502, 506, 511, 512, 513, 514, 515, 516, 517, 521), '501 511 512 / 501 511 512', 'a colleague''s what names the colleague, not what they recorded');
select is(pg_temp.own(3, 501, 502, 506, 511, 512, 513, 514, 515, 516, 517, 521), '514 515 / 514 515', 'a place on the team is no work');
select is(pg_temp.shown(1), '511 all day, 512, 513, 514 all day, 515 all day, 517 all day, 518 all day, 523 all day, 524 all day',
  'the calendar shows the dated work of the project, an event that is done too, and no partner');
select is(pg_temp.shown(2), '511 all day, 512, 513, 514 all day, 515 all day, 517 all day, 518 all day', 'without the purchases for who may not see them');
select is(pg_temp.shown(3), null, 'who may not read the project book sees nothing of it, also when an event names them');

-- ── the time an event becomes ──
do $$ begin perform pg_temp.act_as(2); end $$;
select is(pg_temp.got('convert', pg_temp.work(515, 'Time', '{"worker": null}')), 'DKG11 {"field": "worker", "reason": "missing"}', 'an event becomes nobody''s time');
select is(pg_temp.stands(515), 'Event 203', 'the event stays');
select is(pg_temp.got('convert', pg_temp.work(515, 'Time')), '{}', 'an event without an hour becomes time');
select is(pg_temp.stands(515), 'Time 203', 'of whom the event names');
select is(pg_temp.got('convert', pg_temp.work(515, 'Time')), '{"replayed": true}', 'once');
select is(pg_temp.got('convert', pg_temp.work(513, 'Time')), '{}', 'an event of nobody becomes time');
select is(pg_temp.stands(513), 'Time 202', 'of whoever converts it');
select is(pg_temp.got('convert', pg_temp.work(512, 'Time', pg_temp.by(205))), 'DKG11 {"field": "worker", "reason": "unknown"}', 'a kiosk worked on nothing');
select is(pg_temp.got('convert', pg_temp.work(512, 'Time', pg_temp.by(201))), '{}', 'an event that is done becomes the time of whom is sent');
select is(pg_temp.stands(512), 'Time 201', 'whoever it named before');
do $$ begin perform pg_temp.act_as(1); end $$;
select is(pg_temp.got('convert', pg_temp.work(512, 'Time')), 'DK409 {"reason": "event_changed"}', 'the second who converts it is told that it changed');
do $$ begin perform pg_temp.got('add', pg_temp.work(525, 'Event', pg_temp.by(203))); end $$;
select is(pg_temp.got('convert', pg_temp.work(525, 'Time', jsonb_build_object('supplier', pg_temp.u(601), 'cost', 50))), '{}', 'an event becomes the time of a supplier');
select is(pg_temp.stands(525), 'Time nobody', 'and is no member''s work any more, whoever it named');

-- ── the next event ──
insert into public.project_entries (id, workspace_id, project, kind, label, day, at_time, minutes, worker)
select pg_temp.u(n), pg_temp.u(101), pg_temp.u(402), 'Event', 'Visit ' || n, coalesce(day, (at_time at time zone 'Europe/Paris')::date), at_time, 45, pg_temp.u(worker)
  from (select public.workspace_today(pg_temp.u(101)) d) t, lateral (values
    (701, d - 1, null::timestamptz, 201), (702, null, now() - interval '1 minute', 201), (703, d, null, 203), (704, null, now() + interval '1 minute', null),
    (705, d + 5, (d + 5 + time '00:30') at time zone 'Europe/Paris', 201), (706, d + 5, null, null)) c(n, day, at_time, worker);
select is(pg_temp.next(402), (select jsonb_build_object('id', id, 'label', 'Visit 703', 'day', day, 'minutes', 45, 'worker', pg_temp.u(203))
  from public.project_entries where id = pg_temp.u(703)), 'an event of today without an hour is next all day, before the hours, and says who does it');
do $$ begin perform public.project_work_v1(pg_temp.u(101), 'done', jsonb_build_object('project', pg_temp.u(402), 'id', pg_temp.u(703))); end $$;
select is(pg_temp.next(402), (select jsonb_build_object('id', id, 'label', 'Visit 704', 'day', day, 'at_time', at_time, 'minutes', 45)
  from public.project_entries where id = pg_temp.u(704)), 'once it is done the next hour to come is next; it names nobody');
do $$ begin perform public.project_work_v1(pg_temp.u(101), 'done', jsonb_build_object('project', pg_temp.u(402), 'id', pg_temp.u(704))); end $$;
select is(pg_temp.next(402) ->> 'label', 'Visit 706', 'on a later day too the one without an hour comes first');
do $$ begin perform public.project_work_v1(pg_temp.u(101), 'done', jsonb_build_object('project', pg_temp.u(402), 'id', pg_temp.u(n))) from unnest(array[705, 706]) n; end $$;
select is(pg_temp.next(402), null, 'what was yesterday or a minute ago is not next');

-- ── the table of rights: a place on a team or on an event opens nothing ──
do $$ begin
  perform pg_temp.got('add', pg_temp.work(551, 'Event', pg_temp.by(203)));
  perform pg_temp.got('add', pg_temp.work(552, 'Partner', pg_temp.by(207, jsonb_build_object('project', pg_temp.u(402)))));
end $$;
create temporary table asked (o int primary key, op text, data jsonb);
insert into asked values
  (1, 'assign', pg_temp.event(551, pg_temp.by(202))), (2, 'done', pg_temp.event(551)), (3, 'reopen', pg_temp.event(551)),
  (4, 'add', pg_temp.work(553, 'Time')), (5, 'convert', pg_temp.work(551, 'Time')), (6, 'bill', pg_temp.event(553)), (7, 'draft', pg_temp.event(553)),
  (8, 'invoice', pg_temp.event(553)), (9, 'remove', pg_temp.event(516)), (10, 'list', '{}'), (11, 'overview', pg_temp.event(551)),
  (12, 'create', pg_temp.event(409)), (13, 'update', pg_temp.event(401));
do $$ begin perform pg_temp.act_as(3); end $$;
-- adding and removing time asks for a right of its own
select is(pg_temp.got(op, data), case when op in ('add', 'remove') then 'DKN01 {"reason": "right"}' else 'P0001 admins may not issue invoices here' end,
  op || ' is refused to a member on the team whom the event names') from asked order by o;
do $$ begin perform pg_temp.act_as(7); end $$;
select is(pg_temp.got(op, data), 'P0001 admins may not issue invoices here', op || ' is refused to a member of another team') from asked where o <= 3 order by o;
do $$ begin perform pg_temp.act_as(6); end $$;
select ok(public.has_permission(pg_temp.u(101), 'viewFinances') and not public.has_permission(pg_temp.u(101), 'issueInvoices'), 'a colleague sees the finances and issues no invoice');
select is(pg_temp.got(op, data), 'P0001 admins may not issue invoices here', op || ' is refused to who only sees the finances') from asked where o <= 3 order by o;
do $$ begin perform pg_temp.act_as(8); end $$;
select is(pg_temp.got(op, data), 'P0001 not a member', op || ' is refused to another business') from asked where o <= 3 order by o;
do $$ begin perform pg_temp.act_as(1, '{"client_id": "assistant"}'); end $$;
select is(pg_temp.got(op, data), 'DKN01 not allowed', op || ' writes: an assistant may not') from asked where o <= 3 order by o;
select is(pg_temp.stands(551), 'Event 203', 'nobody of them changed the event');
do $$ begin perform pg_temp.act_as(1); end $$;
select is(pg_temp.got(op, data), '{}', op || ' is the owner''s') from asked where o <= 3 order by o;
select ok((select bool_and(not has_any_column_privilege(r, 'public.project_entries', 'select')) from unnest(array['anon', 'authenticated']) r),
  'no client reads the entries themselves');

select * from finish();
rollback;
