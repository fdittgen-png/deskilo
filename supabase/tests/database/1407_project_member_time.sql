-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A member of a project's team records their own time. It waits until somebody entitled accepts it, and until then it is in no total,
-- no choice and no calendar of the project. They see their projects, their time and their events, never a price or a customer; what
-- they send of a price or another worker is not read. Every refusal stands beside the call that is answered. Rolled back.
begin;
select plan(95);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00001404' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.act_as(n int, more jsonb default '{}') returns void language sql as $f$
  select set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated') || more)::text, true);
$f$;
-- what the operation answers person n, or the code and the detail (without one, the sentence) of its refusal
create function pg_temp.got(n int, op text, data jsonb default '{}', more jsonb default '{}') returns text language plpgsql as $f$
declare
  sentence text;
  detail text;
begin
  perform pg_temp.act_as(n, more);
  return public.project_work_v1(pg_temp.u(101), op, data)::text;
exception when others then
  get stacked diagnostics sentence = message_text, detail = pg_exception_detail;
  return sqlstate || ' ' || coalesce(nullif(detail, ''), sentence);
end
$f$;
-- two hours of a member on project 401, with what the case adds or changes
create function pg_temp.hours(n int, more jsonb default '{}') returns jsonb language sql stable as $f$
  select jsonb_build_object('id', pg_temp.u(n), 'project', pg_temp.u(401), 'kind', 'Time', 'label', 'Work ' || n, 'day', '2026-03-10', 'minutes', 120) || more
$f$;
create function pg_temp.at(n int, more jsonb default '{}') returns jsonb language sql stable as $f$
  select jsonb_build_object('id', pg_temp.u(n), 'project', pg_temp.u(401)) || more
$f$;
-- state, minutes and price of an entry as it stands
create function pg_temp.stands(n int) returns text language sql volatile as $f$
  select coalesce((select concat_ws(' ', coalesce(review, 'posted'), minutes, right(worker::text, 3), trim_scale(sell)) from public.project_entries where id = pg_temp.u(n)), 'gone')
$f$;
-- what the owner is told of project 401: the minutes, the sales ready to invoice, and how many entries are listed
create function pg_temp.totals() returns text language sql volatile as $f$
  select (o ->> 'minutes_posted') || ' ' || (o #>> '{sales,ready}') || ' '
      || (select count(*) from jsonb_array_elements(pg_temp.got(1, 'list')::jsonb -> 'entries') x where x ->> 'kind' = 'Time')
    from (select pg_temp.got(1, 'overview', jsonb_build_object('project', pg_temp.u(401)))::jsonb o) x
$f$;
-- person n decides the last request about an entry: with words it is declined
create function pg_temp.decided(n int, entry int, yes boolean, words text default null) returns text language plpgsql as $f$
declare
  ev uuid := (select event from public.project_entries where id = pg_temp.u(entry));
  detail text;
begin
  perform pg_temp.act_as(n);
  if words is null then perform public.respond_to_event(ev, yes); else perform public.decline_event_v1(ev, words); end if;
  return (select status from public.events where id = ev);
exception when others then
  get stacked diagnostics detail = pg_exception_detail;
  return concat_ws(' ', sqlstate, nullif(detail, ''));
end
$f$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'time1407-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 9) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Time 1407', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"standaloneInvoicing": true, "purchases": true, "projectTime": true}',
   '{"co_owner": ["issueInvoices"], "admin": ["viewFinances"], "member": ["recordProjectTime"]}'),
  (pg_temp.u(102), 'Elsewhere 1407', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(8), '{"standaloneInvoicing": true, "projectTime": true}', '{}');
-- 201 the owner, 202 a co-owner who invoices and is on the team, 203 on the team, 205 a kiosk, 206 sees the finances and may not
-- invoice, 207 on the team of project 402, 208 another business, 209 on the team, 210 a customer
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, co_owner, is_kiosk, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'none', false, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active', false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'none', false, 'active', '2026-01-01'),
  (pg_temp.u(205), pg_temp.u(101), pg_temp.u(5), false, false, 'none', true, 'active', '2026-01-01'),
  (pg_temp.u(206), pg_temp.u(101), pg_temp.u(6), false, true, 'none', false, 'active', '2026-01-01'),
  (pg_temp.u(207), pg_temp.u(101), pg_temp.u(7), false, false, 'none', false, 'active', '2026-01-01'),
  (pg_temp.u(208), pg_temp.u(102), pg_temp.u(8), true, true, 'none', false, 'active', '2026-01-01'),
  (pg_temp.u(209), pg_temp.u(101), pg_temp.u(9), false, false, 'none', false, 'active', '2026-01-01'),
  (pg_temp.u(210), pg_temp.u(101), null, false, false, 'none', false, 'customer', '2026-01-01');
insert into public.freelance_projects (id, workspace_id, customer, title, starts, ends) values
  (pg_temp.u(401), pg_temp.u(101), pg_temp.u(210), 'House extension', '2026-01-05', '2099-12-31'),
  (pg_temp.u(402), pg_temp.u(101), pg_temp.u(210), 'Fit-out', '2026-01-05', null);
insert into public.project_entries (id, workspace_id, project, kind, label, worker, day, at_time, minutes, sell) values
  (pg_temp.u(301), pg_temp.u(101), pg_temp.u(401), 'Partner', 'Carpenter', pg_temp.u(203), '2026-01-05', null, 60, 80),
  (pg_temp.u(302), pg_temp.u(101), pg_temp.u(401), 'Partner', 'Planner', pg_temp.u(202), '2026-01-05', null, 60, 90),
  (pg_temp.u(303), pg_temp.u(101), pg_temp.u(402), 'Partner', 'Painter', pg_temp.u(207), '2026-01-05', null, 60, 70),
  (pg_temp.u(304), pg_temp.u(101), pg_temp.u(401), 'Partner', 'Helper', pg_temp.u(209), '2026-01-05', null, 60, null),
  (pg_temp.u(305), pg_temp.u(101), pg_temp.u(401), 'Event', 'Site visit', pg_temp.u(203), '2026-03-12', '2026-03-12 09:00+01', 60, null),
  (pg_temp.u(306), pg_temp.u(101), pg_temp.u(401), 'Event', 'Handover', pg_temp.u(202), '2026-03-13', null, 60, null),
  (pg_temp.u(307), pg_temp.u(101), pg_temp.u(402), 'Event', 'Colours', pg_temp.u(203), '2026-03-13', null, 60, null);

-- ── two hours, before and after a decision ──
select is(pg_temp.got(3, 'add', pg_temp.hours(501)), '{}', 'a member on the team adds two hours');
select is(pg_temp.totals(), '0 0 0', 'the owner''s totals and list do not hold them');
select is(pg_temp.got(1, 'invoice', pg_temp.at(1, jsonb_build_object('request_id', pg_temp.u(901)))), 'DKG11 {"field": "entries", "reason": "none_open"}', 'nor does the choice for an invoice');
select is(pg_temp.decided(1, 501, true), 'confirmed', 'the owner accepts them');
select is(pg_temp.totals(), '120 16000 1', 'accepted, they are in the totals and the list, at the price of the team row');
select is((select jsonb_array_length(pg_temp.got(1, 'invoice', pg_temp.at(1, jsonb_build_object('request_id', pg_temp.u(902), 'entries', jsonb_build_array(pg_temp.u(501)))))::jsonb -> 'lines')), 1, 'and go on an invoice');

-- ── who may ──
select is(pg_temp.got(n, 'add', pg_temp.hours(510, more)), wants, who) from (values
  (1, 7, '{}'::jsonb, 'DKN01 {"reason": "team"}', 'a member of another team adds nothing here'),
  (2, 3, jsonb_build_object('project', pg_temp.u(402)), 'DKN01 {"reason": "team"}', 'a member of this team adds nothing there'),
  (3, 3, jsonb_build_object('project', pg_temp.u(499)), 'DKN01 {"reason": "team"}', 'a project that does not exist answers the same'),
  (4, 6, '{}', 'DKN01 {"reason": "right"}', 'who sees the finances and has not the right'),
  (5, 5, '{}', 'DKN01 {"reason": "right"}', 'a kiosk'),
  (6, 8, '{}', 'DKN01 {"reason": "right"}', 'another business'),
  (7, 9, '{}', 'DKG11 {"field": "team", "reason": "no_rate"}', 'a team row without a rate says that something is missing there')) c(o, n, more, wants, who) order by o;
select is(pg_temp.got(7, 'add', pg_temp.hours(511, jsonb_build_object('project', pg_temp.u(402)))), '{}', 'control: the other team''s member adds to their own project');
select is(pg_temp.got(3, op, pg_temp.hours(510), '{"client_id": "assistant"}'), 'DKN01 {"reason": "right"}', 'an assistant is refused ' || op)
  from unnest(array['add', 'submit', 'withdraw', 'remove']) op;
select is(pg_temp.got(n, 'mine'), wants, who) from (values (1, 6, 'DKN01 {"reason": "right"}', 'mine is not for who has not the right'),
  (2, 8, 'DKN01 {"reason": "right"}', 'nor for another business'), (3, 5, 'DKN01 {"reason": "right"}', 'nor for a kiosk')) c(o, n, wants, who) order by o;
select matches(pg_temp.got(3, op, data), '^P0001 ', 'the right opens nothing else: ' || op) from (values ('list', '{}'::jsonb), ('overview', pg_temp.at(1)),
  ('set_billable', pg_temp.at(501, '{"billable": false}')), ('close_project', pg_temp.at(1)), ('invoice', pg_temp.at(1))) c(op, data);
do $$ begin update public.workspaces set feature_flags = feature_flags || '{"projectTime": false}' where id = pg_temp.u(101); end $$;
select is(pg_temp.got(3, 'add', pg_temp.hours(510)), 'DKN01 {"reason": "feature"}', 'switched off, nobody records time');
select is(pg_temp.got(3, 'mine'), 'DKN01 {"reason": "feature"}', 'nor reads their own');
select is(pg_temp.got(1, 'add', pg_temp.hours(512, '{"sell": 50}')), '{}', 'control: the owner records time as before');
do $$ begin update public.workspaces set feature_flags = feature_flags || '{"projectTime": true}' where id = pg_temp.u(101); end $$;

-- ── what is sent ──
select is(pg_temp.got(3, 'add', pg_temp.hours(520, more)), 'DKG11 ' || wants, what) from (values
  (1, '{"minutes": 0}'::jsonb, '{"field": "minutes", "reason": "not_positive"}', 'no time'),
  (2, '{"minutes": -60}', '{"field": "minutes", "reason": "not_positive"}', 'less than none'),
  (3, '{"minutes": 1441}', '{"field": "minutes", "reason": "too_large"}', 'more than a day'),
  (4, '{"minutes": 525601}', '{"field": "minutes", "reason": "too_large"}', 'more than a year'),
  (5, '{"day": "2026-01-04"}', '{"field": "day", "reason": "outside_project"}', 'a day before the project'),
  (6, '{"day": "2098-01-01"}', '{"field": "day", "reason": "in_future"}', 'a day to come'),
  (7, '{"at_time": "2026-03-11T09:00:00+01:00"}', '{"field": "day", "reason": "outside_project"}', 'an hour of another day'),
  (8, '{"label": " "}', '{"field": "label", "reason": "missing"}', 'no words'),
  (9, '{"kind": "Sale"}', '{"field": "kind", "reason": "unexpected"}', 'a sale'),
  (10, '{"kind": "Partner"}', '{"field": "kind", "reason": "unexpected"}', 'a place on the team'),
  (11, '{"id": null}', '{"field": "id", "reason": "missing"}', 'no id')) c(o, more, wants, what) order by o;
select is(pg_temp.got(3, 'add', pg_temp.hours(521, jsonb_build_object('minutes', 1440, 'sell', 500, 'cost', 500, 'worker', pg_temp.u(202), 'supplier', pg_temp.u(601), 'billable', false))),
  '{}', 'a whole day, with a price and a worker of their own choice');
select is(pg_temp.stands(521), 'awaiting 1440 203 80', 'is their own time at the price of the team');
-- the payload is compared whole; no other column holds the amount (searched by value: a time stamp may contain any digits)
select ok((select not exists (select 1 from jsonb_each_text(to_jsonb(e) - 'payload') c(name, held) where c.held = '500') and e.payload = jsonb_build_object('project_id', pg_temp.u(401), 'project', 'House extension', 'entry_id', pg_temp.u(521), 'day', '2026-03-10',
    'minutes', 1440, 'description', 'Work 521') and e.actor_member_id = pg_temp.u(203) and e.subject_member_id = pg_temp.u(203)
  from public.events e where e.payload ->> 'entry_id' = pg_temp.u(521)::text), 'the request says project, day, length and words, and nothing of a price');
select is(pg_temp.got(3, 'add', pg_temp.hours(501)), '{"replayed": true}', 'the same request again is there once');
select is(pg_temp.got(3, 'add', pg_temp.hours(501, '{"minutes": 60}')), 'DKG30 this request id already holds another request', 'the same id with other content is another request');

-- ── what they read ──
select is((select string_agg(k, ' ' order by k collate "C") from jsonb_object_keys(pg_temp.got(3, 'mine')::jsonb) k), 'entries events projects', 'mine has three parts');
select is((select string_agg(distinct k, ' ' order by k) from jsonb_array_elements(pg_temp.got(3, 'mine')::jsonb -> part) x, jsonb_object_keys(x) k), keys, 'the keys of ' || part)
  from (values ('projects', 'closed_on ends id starts title'), ('entries', 'at_time day id label minutes project reason state'),
    ('events', 'at_time day done_on id label minutes place project')) c(part, keys);
select is((select string_agg(right(x ->> 'id', 3), ' ' order by x ->> 'id') from jsonb_array_elements(pg_temp.got(n, 'mine')::jsonb -> part) x), ids, 'person ' || n || ', ' || part)
  from (values (3, 'projects', '401'), (3, 'entries', '501 521'), (3, 'events', '305'), (7, 'projects', '402'), (7, 'entries', '511'), (7, 'events', null)) c(n, part, ids);
select is((select string_agg(x ->> 'state', ' ' order by x ->> 'id') from jsonb_array_elements(pg_temp.got(3, 'mine')::jsonb -> 'entries') x), 'posted awaiting',
  'accepted time is posted, also when it stands on an invoice');

-- ── who may invoice posts at once ──
do $$ begin update public.workspaces set role_permissions = '{"co_owner": ["issueInvoices", "recordProjectTime"], "admin": ["viewFinances"], "member": ["recordProjectTime"]}' where id = pg_temp.u(101); end $$;
select is(pg_temp.got(2, 'add', pg_temp.hours(530, '{"sell": 95}')), '{}', 'somebody on the team who may invoice adds time');
select is(pg_temp.stands(530), 'posted 120 202 95', 'at once, at the price they say');
select is((select count(*)::int from public.events where payload ->> 'entry_id' = pg_temp.u(530)::text), 0, 'and asks nobody');
select is((select x ->> 'state' from jsonb_array_elements(pg_temp.got(2, 'mine')::jsonb -> 'entries') x), 'posted', 'they read it as their own time');
select is(pg_temp.got(2, 'add', pg_temp.hours(531)), '{}', 'from the page of a member, without a word of the price, they add time like everybody');
select is(pg_temp.stands(531), 'awaiting 120 202 90', 'it waits, at the rate of their place on the team');
select is(pg_temp.got(2, 'withdraw', pg_temp.at(531)) || pg_temp.got(2, 'remove', pg_temp.at(531)), '{}{}', 'they take it back and out');
select is(pg_temp.got(1, 'add', pg_temp.hours(532)), 'DKN01 {"reason": "team"}', 'the owner, who is not on the team, is told so');

-- ── the rate of a member who is on the team already ──
insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u(601), pg_temp.u(101), '1', 'Atelier Plume');
insert into public.project_entries (id, workspace_id, project, kind, label, supplier, day, minutes) values
  (pg_temp.u(308), pg_temp.u(101), pg_temp.u(401), 'Partner', 'Printer', pg_temp.u(601), '2026-01-05', 60);
select is(pg_temp.got(1, 'rate', pg_temp.at(304, '{"sell": "55.5"}')), '{}', 'the owner sets a rate');
select is(pg_temp.got(1, 'rate', pg_temp.at(304, '{"sell": "55.50"}')), '{"replayed": true}', 'the rate that stands is there already');
select is(pg_temp.got(9, 'add', pg_temp.hours(550)), '{}', 'the member records time from now on');
select is(pg_temp.stands(550), 'awaiting 120 209 55.5', 'at that rate');
select is(pg_temp.got(2, 'rate', pg_temp.at(304, '{"sell": 60}')), '{}', 'a co-owner who may invoice sets another one');
select is(pg_temp.stands(550), 'awaiting 120 209 55.5', 'what was recorded keeps its rate');
select is(pg_temp.got(1, 'rate', pg_temp.at(304, more)), 'DKG11 ' || wants, what) from (values
  (1, '{"sell": 0}'::jsonb, '{"field": "sell", "reason": "not_positive"}', 'an hour for nothing'),
  (2, '{"sell": -1}', '{"field": "sell", "reason": "not_positive"}', 'a rate below nothing'),
  (3, '{"sell": 10000000000}', '{"field": "sell", "reason": "too_large"}', 'more than an amount holds'),
  (4, '{"sell": 60.005}', '{"field": "sell", "digits": 2, "reason": "precision"}', 'more decimals than the currency has'),
  (5, '{}', '{"field": "sell", "reason": "missing"}', 'no word of a rate takes none away')) c(o, more, wants, what) order by o;
select matches(pg_temp.got(n, 'rate', pg_temp.at(304, '{"sell": 500}')), '^P0001 ', who || ' sets no rate') from (values (1, 9, 'the member'),
  (2, 6, 'who sees the finances and may not invoice'), (3, 5, 'a kiosk'), (4, 8, 'another business')) c(o, n, who) order by o;
select is(pg_temp.got(1, 'rate', pg_temp.at(n, '{"sell": 500}')), 'DKG11 {"field": "id", "reason": "not_a_member"}', what || ' has no rate') from (values
  (308, 'a supplier on the team'), (305, 'an event')) c(n, what);
do $$ begin update public.freelance_projects set closed_on = '2026-03-31' where id = pg_temp.u(401); end $$;
select is(pg_temp.got(1, 'rate', pg_temp.at(304, '{"sell": 61}')), 'DKG11 {"field": "project", "reason": "closed"}', 'a closed project takes no rate');
do $$ begin update public.freelance_projects set closed_on = null where id = pg_temp.u(401); end $$;
select is((select trim_scale(sell) from public.project_entries where id = pg_temp.u(304)), 60::numeric, 'and none of the refused ones stands');
select is(pg_temp.got(1, 'rate', pg_temp.at(304, '{"sell": null}')), '{}', 'the owner takes the rate away');
select is(pg_temp.got(9, 'add', pg_temp.hours(551)), 'DKG11 {"field": "team", "reason": "no_rate"}', 'without one the member records nothing');

-- ── without the review ──
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'project.member_time_review', 'false');
select is(pg_temp.got(3, 'add', pg_temp.hours(540)), '{}', 'without the review a member adds time');
select is(pg_temp.stands(540), 'posted 120 203 80', 'it is posted at once');
select is((select count(*)::int from public.events where payload ->> 'entry_id' = pg_temp.u(540)::text), 0, 'and no request is filed');

-- ── the right taken away ──
do $$ begin update public.workspaces set role_permissions = '{"member": []}' where id = pg_temp.u(101); end $$;
select is(pg_temp.got(3, op, pg_temp.at(521)), 'DKN01 {"reason": "right"}', 'without the right there is no ' || op) from unnest(array['mine', 'withdraw', 'add', 'remove']) op;
select is(pg_temp.stands(521), 'awaiting 1440 203 80', 'what waited goes on waiting');
select is(pg_temp.decided(1, 521, true), 'confirmed', 'and is still decided');
select is(pg_temp.stands(521), 'posted 1440 203 80', 'the hours count');

select * from finish();
rollback;
