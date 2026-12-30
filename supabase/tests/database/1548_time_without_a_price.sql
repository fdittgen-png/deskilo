-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Hours the business works for itself. Time that is not billable stands without a price, on a project and from the page of a member
-- whose place on the team has no rate; time that is billable and every sale keep needing one. Such hours count in the hours, the cost
-- and the margin, no invoice offers them, and a price given later makes them billable. Rolled back.
begin;
select plan(94);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00001548' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.act_as(n int) returns void language sql as $f$
  select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
$f$;
-- what the operation answers person n, or the code and the detail (without one, the sentence) of its refusal
create function pg_temp.got(n int, op text, data jsonb default '{}') returns text language plpgsql as $f$
declare
  sentence text;
  detail text;
begin
  perform pg_temp.act_as(n);
  return public.project_work_v1(pg_temp.u(101), op, data)::text;
exception when others then
  get stacked diagnostics sentence = message_text, detail = pg_exception_detail;
  return sqlstate || ' ' || coalesce(nullif(detail, ''), sentence);
end
$f$;
create function pg_temp.at(n int, more jsonb default '{}') returns jsonb language sql stable as $f$
  select jsonb_build_object('id', pg_temp.u(n), 'project', pg_temp.u(401)) || more
$f$;
-- two hours on project 401, with what the case adds or changes
create function pg_temp.hours(n int, more jsonb default '{}') returns jsonb language sql stable as $f$
  select pg_temp.at(n, jsonb_build_object('kind', 'Time', 'label', 'Work ' || n, 'day', '2026-03-10', 'minutes', 120) || more)
$f$;
-- how an entry stands: the state of its review, whether it is billable, its price and its cost ('-' for none)
create function pg_temp.stands(n int) returns text language sql volatile as $f$
  select coalesce((select concat_ws(' ', coalesce(review, 'posted'), billable, coalesce(trim_scale(sell)::text, '-'), coalesce(trim_scale(cost_net)::text, '-'))
    from public.project_entries where id = pg_temp.u(n)), 'gone')
$f$;
-- the answer of the overview of a project to the owner
create function pg_temp.told(p int) returns jsonb language sql volatile as $f$
  select pg_temp.got(1, 'overview', jsonb_build_object('project', pg_temp.u(p)))::jsonb
$f$;
-- a direct write of one entry, or the constraint that refuses it
create function pg_temp.row_of(p_kind text, p_billable boolean, p_sell numeric) returns text language plpgsql as $f$
declare rule text; begin
  insert into public.project_entries (id, workspace_id, project, kind, label, day, minutes, sell, billable)
    values (gen_random_uuid(), pg_temp.u(101), pg_temp.u(404), p_kind, 'Row', '2026-03-10', 60, p_sell, p_billable);
  return 'taken';
exception when check_violation then get stacked diagnostics rule = constraint_name; return rule; end
$f$;
-- a change of one entry that stands, or the constraint that refuses it
create function pg_temp.turned(n int, p_change text) returns text language plpgsql as $f$
declare rule text; begin
  execute format('update public.project_entries set %s where id = %L', p_change, pg_temp.u(n)); return 'taken';
exception when check_violation then get stacked diagnostics rule = constraint_name; return rule; end
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'own1548-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 6) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Own hours 1548', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"standaloneInvoicing": true, "purchases": true, "projectTime": true, "projectMilestones": true, "projectMetrics": true, "billingCustomers": true, "invoicing": true}',
   '{"co_owner": ["issueInvoices", "recordProjectTime"], "admin": ["viewFinances"], "member": ["recordProjectTime"]}');
-- 201 the owner, 202 who invoices and is on the team without a rate, 203 on the team with a rate, 204 on the team without one, 205 not
-- on the team, 206 without the right to record time, 210 and 211 two records of one customer
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, co_owner, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'none', 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active', 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'none', 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'none', 'active', '2026-01-01'),
  (pg_temp.u(205), pg_temp.u(101), pg_temp.u(5), false, false, 'none', 'active', '2026-01-01'),
  (pg_temp.u(206), pg_temp.u(101), pg_temp.u(6), false, true, 'none', 'active', '2026-01-01'),
  (pg_temp.u(210), pg_temp.u(101), null, false, false, 'none', 'customer', '2026-01-01'),
  (pg_temp.u(211), pg_temp.u(101), null, false, false, 'none', 'customer', '2026-01-01');
insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u(601), pg_temp.u(101), '1', 'Atelier Plume');
insert into public.freelance_projects (id, workspace_id, customer, title, starts, ends)
select pg_temp.u(n), pg_temp.u(101), pg_temp.u(210), 'Project ' || n, '2026-01-05', '2099-12-31' from generate_series(401, 405) n;
insert into public.project_entries (id, workspace_id, project, kind, label, worker, day, at_time, minutes, sell) values
  (pg_temp.u(301), pg_temp.u(101), pg_temp.u(401), 'Partner', 'Carpenter', pg_temp.u(203), '2026-01-05', null, 60, 80),
  (pg_temp.u(302), pg_temp.u(101), pg_temp.u(401), 'Partner', 'Planner', pg_temp.u(202), '2026-01-05', null, 60, null),
  (pg_temp.u(303), pg_temp.u(101), pg_temp.u(401), 'Partner', 'Helper', pg_temp.u(204), '2026-01-05', null, 60, null),
  (pg_temp.u(304), pg_temp.u(101), pg_temp.u(402), 'Partner', 'Helper', pg_temp.u(204), '2026-01-05', null, 60, 45),
  (pg_temp.u(305), pg_temp.u(101), pg_temp.u(401), 'Event', 'Meeting', null, '2026-03-12', '2026-03-12 09:00+01', 60, null),
  (pg_temp.u(306), pg_temp.u(101), pg_temp.u(401), 'Event', 'Cleaning', null, '2026-03-13', '2026-03-13 09:00+01', 60, null);

-- ── the table holds the rule on every path ──
select is(pg_temp.row_of(kind, billable, sell), wants, what) from (values
  (1, 'Time', false, null::numeric, 'taken', 'time that is not billable stands without a price'),
  (2, 'Time', false, 80, 'taken', 'and with one, as before'),
  (3, 'Time', true, 80, 'taken', 'billable time with a price'),
  (4, 'Time', true, null, 'project_entries_billed_price', 'billable time needs one'),
  (5, 'Sale', true, null, 'project_entries_billed_price', 'so does a sale'),
  (6, 'Sale', false, null, 'project_entries_billed_price', 'also one that is taken off the bill')) c(o, kind, billable, sell, wants, what) order by o;

-- ── the owner writes it down on the project ──
select is(pg_temp.got(1, 'add', pg_temp.hours(501, '{"billable": false}')), '{}', 'an hour for the business itself is asked for no price');
select is(pg_temp.stands(501), 'posted false - -', 'it stands without one, not billable');
select is(pg_temp.got(1, 'add', pg_temp.hours(501, '{"billable": false}')), '{"replayed": true}', 'the same request again is there once');
select is(pg_temp.got(1, 'add', pg_temp.hours(501, '{"billable": false, "minutes": 60}')), 'DKG30 this request id already holds another request', 'with other content it is another request');
select is((select right(worker::text, 3) from public.project_entries where id = pg_temp.u(501)), '201', 'the owner, who is on no team, worked it');
select is(pg_temp.got(1, 'add', pg_temp.hours(502, jsonb_build_object('billable', false, 'supplier', pg_temp.u(601), 'cost_net', 20))), '{}', 'work of a supplier keeps its cost');
select is(pg_temp.stands(502), 'posted false - 20', 'and has no price');
select is(pg_temp.got(1, 'add', pg_temp.hours(510, jsonb_build_object('worker', pg_temp.u(201)) || more)), 'DKG11 ' || wants, what) from (values
  (1, '{}'::jsonb, '{"field": "sell", "reason": "missing"}', 'billable time without a price is refused as before'),
  (2, '{"billable": true}', '{"field": "sell", "reason": "missing"}', 'also when it says that it is billable'),
  (3, '{"billable": null}', '{"field": "sell", "reason": "missing"}', 'or says nothing of it'),
  (4, '{"billable": true, "sell": 0}', '{"field": "sell", "reason": "not_positive"}', 'a price of nothing is none'),
  (5, '{"billable": false, "sell": 80}', '{"field": "sell", "reason": "unexpected"}', 'a price beside not billable is not dropped without a word'),
  (6, '{"billable": false, "kind": "Sale"}', '{"field": "billable", "reason": "unexpected"}', 'a sale is taken off the bill on its card'),
  (7, '{"billable": false, "kind": "Event"}', '{"field": "billable", "reason": "unexpected"}', 'an event is never billed'),
  (8, '{"billable": false, "minutes": 0}', '{"field": "minutes", "reason": "not_positive"}', 'the hours are checked as before'),
  (9, '{"billable": false, "day": "2025-01-01"}', '{"field": "day", "reason": "outside_project"}', 'the day too')) c(o, more, wants, what) order by o;
select is(pg_temp.got(1, 'add', pg_temp.hours(510, jsonb_build_object('billable', false, 'supplier', pg_temp.u(601), 'cost_net', more))), 'DKG11 ' || wants, 'the cost is checked: ' || more)
  from (values (1, -1, '{"field": "cost_net", "reason": "not_positive"}'), (2, 0.001, '{"field": "cost_net", "digits": 2, "reason": "precision"}')) c(o, more, wants) order by o;
select is(pg_temp.stands(510), 'gone', 'nothing of what was refused is kept');
select is(pg_temp.got(1, 'add', pg_temp.hours(503, jsonb_build_object('worker', pg_temp.u(201), 'sell', 80, 'billable', true))), '{}', 'billable with a price goes as before');
select is(pg_temp.stands(503), 'posted true 80 -', 'and is billable');
select is(pg_temp.got(1, 'convert', pg_temp.hours(305, '{"billable": false, "day": "2026-03-12", "minutes": 60}')), '{}', 'an event becomes time that is not billable');
select is(pg_temp.stands(305), 'posted false - -', 'without a price');
select is(pg_temp.got(1, 'convert', pg_temp.hours(306, '{"day": "2026-03-13", "minutes": 60}')), 'DKG11 {"field": "sell", "reason": "missing"}', 'without the word it needs a price as before');
select is((select kind from public.project_entries where id = pg_temp.u(306)), 'Event', 'and the event stays');

-- ── who may not ──
select matches(pg_temp.got(6, 'add', pg_temp.hours(511, '{"billable": false}')), '^DKN01 ', 'who may neither invoice nor record time writes nothing');
select is(pg_temp.got(5, 'add', pg_temp.hours(511, '{"billable": false}')), 'DKN01 {"reason": "team"}', 'nor a member of no team of the project');

-- ── a member on their own page ──
do $$ begin perform set_config('time1548.review', 'on', true); end $$;
select is((select string_agg(right(x ->> 'id', 3) || ' ' || (x ->> 'rated'), ', ' order by x ->> 'id') from jsonb_array_elements(pg_temp.got(n, 'mine')::jsonb -> 'projects') x), wants, what)
  from (values (1, 3, '401 true', 'who has a rate reads that they have one'), (2, 4, '401 false, 402 true', 'who has none on one project reads it of that one'),
    (3, 2, '401 false', 'also who may invoice')) c(o, n, wants, what) order by o;
select is(pg_temp.got(3, 'add', pg_temp.hours(520)) || pg_temp.stands(520), '{}awaiting true 80 -', 'with a rate the time is billable at it, as before');
select is(pg_temp.got(4, 'add', pg_temp.hours(521)) || pg_temp.stands(521), '{}awaiting false - -', 'without a rate it is taken in, not billable, and waits like any other');
select is(pg_temp.got(4, 'add', pg_temp.hours(521)), '{"replayed": true}', 'sent again it is there once');
select is(pg_temp.got(2, 'add', pg_temp.hours(522)) || pg_temp.stands(522), '{}awaiting false - -', 'the same for who may invoice, from the page of a member');
select is(pg_temp.got(1, 'set_billable', pg_temp.at(521, '{"billable": true, "sell": 50}')), 'DKG11 {"field": "id", "state": "awaiting", "reason": "not_ready"}', 'what waits is priced by nobody');
select is(pg_temp.got(4, 'withdraw', pg_temp.at(521)) || pg_temp.stands(521), '{}returned false - -', 'the member takes it back');
select is(pg_temp.got(1, 'rate', pg_temp.at(303, '{"sell": 45}')) || pg_temp.stands(521), '{}returned false - -', 'a rate set later changes nothing that stands');
select is(pg_temp.got(4, 'submit', pg_temp.at(521, '{"minutes": 90}')) || pg_temp.stands(521), '{}awaiting false - -', 'sent again it keeps what it has');
select is(pg_temp.got(4, 'add', pg_temp.hours(523)) || pg_temp.stands(523), '{}awaiting true 45 -', 'new time has the new rate');
do $$ begin perform pg_temp.act_as(1); perform public.respond_to_event((select event from public.project_entries where id = pg_temp.u(521)), true); end $$;
select is(pg_temp.stands(521), 'posted false - -', 'accepted, it is time of the project that is not billable');
select is(pg_temp.got(1, 'rate', pg_temp.at(303, '{"sell": null}')), '{}', 'the rate is taken away again');
insert into public.setting_values (workspace_id, key, value) values (pg_temp.u(101), 'project.member_time_review', 'false'::jsonb);
select is(pg_temp.got(4, 'add', pg_temp.hours(524)) || pg_temp.stands(524), '{}posted false - -', 'without a review it is posted at once, not billable');

-- ── a price later ──
select is(pg_temp.got(1, 'set_billable', pg_temp.at(524, more)), 'DKG11 ' || wants, what) from (values
  (1, '{"billable": true}'::jsonb, '{"field": "sell", "reason": "missing"}', 'billable needs a price'),
  (2, '{"billable": true, "sell": null}', '{"field": "sell", "reason": "missing"}', 'an empty one is none'),
  (3, '{"billable": true, "sell": 0}', '{"field": "sell", "reason": "not_positive"}', 'nothing is no price'),
  (4, '{"billable": true, "sell": 1.234}', '{"field": "sell", "digits": 2, "reason": "precision"}', 'nor is a part of a cent'),
  (5, '{"billable": true, "sell": 99999999999}', '{"field": "sell", "reason": "too_large"}', 'nor more than the column holds'),
  (6, '{"billable": false, "sell": 50}', '{"field": "sell", "reason": "unexpected"}', 'what stays off the bill takes no price')) c(o, more, wants, what) order by o;
select is(pg_temp.stands(524), 'posted false - -', 'a refusal changes nothing');
select matches(pg_temp.got(4, 'set_billable', pg_temp.at(524, '{"billable": true, "sell": 50}')), '^P0001 ', 'the member prices nothing');
select is(pg_temp.got(1, 'set_billable', pg_temp.at(524, '{"billable": true, "sell": 50}')) || pg_temp.stands(524), '{}posted true 50 -', 'with one it is billable at it');
select is(pg_temp.got(1, 'set_billable', pg_temp.at(524, '{"billable": true, "sell": "50.00"}')), '{"replayed": true}', 'the same request again is answered');
select is(pg_temp.got(1, 'set_billable', pg_temp.at(524, '{"billable": true, "sell": 60}')), 'DKG11 {"field": "sell", "reason": "unexpected"}', 'another price does not take its place');
select is(pg_temp.got(1, 'set_billable', pg_temp.at(503, '{"billable": false}')) || pg_temp.got(1, 'set_billable', pg_temp.at(503, '{"billable": true, "sell": 90}')),
  '{}DKG11 {"field": "sell", "reason": "unexpected"}', 'nor that of an entry somebody took off the bill');
select is(pg_temp.got(1, 'set_billable', pg_temp.at(503, '{"billable": true}')) || pg_temp.stands(503), '{}posted true 80 -', 'which goes back on it as before');

-- ── a milestone makes nothing billable that has no price ──
do $$ begin
  perform pg_temp.act_as(1);
  insert into public.project_milestones (id, workspace_id, project, title, weight, amount, needs_acceptance, revision) values
    (pg_temp.u(531), pg_temp.u(101), pg_temp.u(401), 'Priced', 1, 700, false, 1), (pg_temp.u(532), pg_temp.u(101), pg_temp.u(401), 'By the hour', 1, null, false, 1);
end $$;
create function pg_temp.moved(m int, more jsonb default '{}') returns text language sql volatile as $f$
  select pg_temp.got(1, 'set_milestone', pg_temp.at(501, jsonb_build_object('milestone', case when m > 0 then pg_temp.u(m) end) || more)) $f$;
select is(pg_temp.moved(531, '{"extra": true}'), 'DKG11 {"field": "sell", "reason": "missing"}', 'on top of a priced milestone it would need a price, and is told so');
select is(pg_temp.moved(531) || pg_temp.stands(501), '{}posted false - -', 'under one it stays not billable');
select is(pg_temp.moved(531, '{"extra": true}'), 'DKG11 {"field": "sell", "reason": "missing"}', 'also when it stands there already');
select is(pg_temp.moved(532) || pg_temp.stands(501), '{}posted false - -', 'from there to one by the hour it stays so');
select is(pg_temp.moved(531) || pg_temp.moved(0) || pg_temp.stands(501), '{}{}posted false - -', 'and when it leaves the priced one');
select is(pg_temp.got(1, 'add', pg_temp.hours(533, jsonb_build_object('billable', false, 'milestone', pg_temp.u(532)))) || pg_temp.stands(533), '{}posted false - -', 'written down for a milestone it is not billable either');
select is(pg_temp.got(1, 'add', pg_temp.hours(534, jsonb_build_object('billable', false, 'milestone', pg_temp.u(531), 'extra', true))), 'DKG11 {"field": "extra", "reason": "unexpected"}', 'on top of the price and not billable is two things at once');

-- ── the figures, and the bill ──
select is(pg_temp.got(1, 'add', pg_temp.hours(540, jsonb_build_object('project', pg_temp.u(403), 'billable', false))), '{}', 'project 403 has two hours of the business');
select is(pg_temp.got(1, 'add', pg_temp.hours(541, jsonb_build_object('project', pg_temp.u(403), 'billable', false, 'supplier', pg_temp.u(601), 'cost_net', 20))), '{}', 'and two of a supplier at 20');
select is((select concat_ws(' ', o ->> 'minutes_posted', o ->> 'sales', o ->> 'cost', o ->> 'margin') from (select pg_temp.told(403) o) x),
  '240 {"paid": 0, "ready": 0, "planned": 0, "invoiced": 0, "in_review": 0} 4000 -4000', 'four hours, their cost, no sale');
select is((select concat_ws(' ', x ->> 'state', coalesce(x ->> 'sell', '-')) from jsonb_array_elements(pg_temp.got(1, 'entries', jsonb_build_object('project', pg_temp.u(403)))::jsonb -> 'entries') x where x ->> 'id' = pg_temp.u(540)::text),
  'not_billable -', 'the list names no price');
select is(pg_temp.got(1, 'invoice', jsonb_build_object('project', pg_temp.u(403), 'request_id', pg_temp.u(901))), 'DKG11 {"field": "entries", "reason": "none_open"}', 'an invoice of the project offers none of it');
select is(pg_temp.got(1, 'invoice', jsonb_build_object('project', pg_temp.u(403), 'request_id', pg_temp.u(902), 'entries', jsonb_build_array(pg_temp.u(540)))),
  'DKG11 {"field": "entries", "reason": "not_ready", "entries": [{"id": "' || pg_temp.u(540) || '", "state": "not_billable"}]}', 'nor takes it when it is named');
select is((select concat_ws(' ', x ->> 'minutes', x ->> 'billable_minutes') from (select public.kpi_project_hours(pg_temp.u(101), '2026-03', '2026-03') k) y, jsonb_array_elements(k -> 'projects') x where x ->> 'project_id' = pg_temp.u(403)::text),
  '240 0', 'the hours of the business hold them, none billable');
select is((select concat_ws(' ', x ->> 'sales_minor', x ->> 'cost_minor', x ->> 'margin_minor') from (select public.kpi_project_margin(pg_temp.u(101), '2026-03', '2026-03') k) y, jsonb_array_elements(k -> 'projects') x where x ->> 'project_id' = pg_temp.u(403)::text),
  '0 4000 -4000', 'the margin holds the cost and no sale');
select is(pg_temp.got(1, 'documents', jsonb_build_object('project', pg_temp.u(403))), '{"documents": []}', 'no document comes of them');
select is(pg_temp.got(1, 'bill', pg_temp.at(541, jsonb_build_object('project', pg_temp.u(403)))), '{}', 'the supplier''s bill is made of the cost');
select is((select concat_ws(' ', (invoice is null), (bill is not null)) from public.project_entries where id = pg_temp.u(541)), 't t', 'and no invoice');
select is(pg_temp.got(1, 'close_project', jsonb_build_object('project', pg_temp.u(403))), '{}', 'a project with only such hours is closed');
select is(pg_temp.got(1, 'add', pg_temp.hours(542, jsonb_build_object('project', pg_temp.u(403), 'billable', false))), 'DKG11 {"field": "project", "reason": "closed"}', 'closed, it takes no more');
select is(pg_temp.got(1, 'set_billable', pg_temp.at(540, jsonb_build_object('project', pg_temp.u(403), 'billable', true, 'sell', 50))), 'DKG11 {"field": "project", "reason": "closed"}', 'and none becomes billable');
select is(pg_temp.got(1, 'invoice', pg_temp.at(1, jsonb_build_object('request_id', pg_temp.u(903), 'entries', jsonb_build_array(pg_temp.u(524)))))::jsonb #>> '{lines,0,unit_price}', '50.00', 'time that got its price later is invoiced at it');
select is(pg_temp.got(1, 'remove', pg_temp.at(501)) || pg_temp.stands(501), '{}gone', 'such time is taken out like any other');

-- ── what was written stays right when two records of one person become one ──
insert into public.project_entries (id, workspace_id, project, kind, label, worker, day, minutes, sell, billable) values
  (pg_temp.u(550), pg_temp.u(101), pg_temp.u(404), 'Time', 'Accounts', pg_temp.u(211), '2026-03-10', 60, null, false);
do $$ begin
  perform pg_temp.act_as(1);
  perform public.records_join_v1(pg_temp.u(101), pg_temp.u(210), pg_temp.u(211),
    public.records_join_preview_v1(pg_temp.u(101), pg_temp.u(210), pg_temp.u(211)) ->> 'revision', gen_random_uuid());
end $$;
select is((select right(worker::text, 3) from public.project_entries where id = pg_temp.u(550)) || ' ' || pg_temp.stands(550), '210 posted false - -', 'the time moves with its record and stays without a price');

-- ── nothing that stood is changed by the rule ──
select is(pg_temp.turned(503, 'sell = null'), 'project_entries_billed_price', 'a price of billable time is not lost on any path');
select is(pg_temp.turned(550, 'billable = true'), 'project_entries_billed_price', 'nor does time without one become billable on any path');
select * from finish();
rollback;
