-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The milestones of a project: their weight says how much is delivered, and one with an amount is exactly one line to invoice, when it
-- was achieved or, where the customer accepts it, when they did. Hours under such a price are not invoiced beside it. Every refusal
-- stands beside the call that is answered. Rolled back.
begin;
select plan(0);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-1437' || lpad(n::text, 8, '0'))::uuid;
$$;
create function pg_temp.act_as(n int, more jsonb default '{}') returns void language sql as $f$
  select set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated') || more)::text, true);
$f$;
-- what the project book answers person n, or the code and the detail (without one, the sentence) of its refusal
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
-- the same for the door of the milestones: milestone m, with the revision it has now unless the case sends another
create function pg_temp.does(n int, op text, m int, data jsonb default '{}', more jsonb default '{}') returns text language plpgsql as $f$
declare
  sentence text;
  detail text;
begin
  perform pg_temp.act_as(n, more);
  return public.project_milestone_v1(pg_temp.u(101), op, jsonb_strip_nulls(jsonb_build_object('id', pg_temp.u(m),
    'expected_revision', (select revision from public.project_milestones where id = pg_temp.u(m)))) || data)::text;
exception when others then
  get stacked diagnostics sentence = message_text, detail = pg_exception_detail;
  return sqlstate || ' ' || coalesce(nullif(detail, ''), sentence);
end
$f$;
-- a new milestone of project p, saved by the owner
create function pg_temp.fresh(m int, p int, weight int, more jsonb default '{}') returns text language sql volatile as $f$
  select pg_temp.does(1, 'save', m, jsonb_build_object('project', pg_temp.u(p), 'title', 'Milestone ' || m, 'weight', weight) || more)
$f$;
-- percent and next milestone of a project
create function pg_temp.told(p int) returns text language sql volatile as $f$
  select concat_ws(' ', coalesce(o ->> 'percent', 'none'), right(o #>> '{next_milestone,id}', 3), o #>> '{next_milestone,due}')
    from (select pg_temp.got(1, 'overview', jsonb_build_object('project', pg_temp.u(p)))::jsonb o) x
$f$;
-- one milestone as the project book tells it: its state, then the state of its line
create function pg_temp.reads(m int, p int) returns text language sql volatile as $f$
  select concat_ws(' ', x ->> 'state', x #>> '{line,state}') from jsonb_array_elements(pg_temp.got(1, 'milestones', jsonb_build_object('project', pg_temp.u(p)))::jsonb -> 'milestones') x
   where x ->> 'id' = pg_temp.u(m)::text
$f$;
-- the entries under a milestone: how many, of them billable, and the sum of the sales
create function pg_temp.under(m int) returns text language sql volatile as $f$
  select concat_ws(' ', count(*), count(*) filter (where billable), trim_scale(sum(sell) filter (where kind = 'Sale'))) from public.project_entries where milestone = pg_temp.u(m)
$f$;
-- two hours of work on project p, with what the case adds
create function pg_temp.hours(n int, p int, more jsonb default '{}') returns jsonb language sql stable as $f$
  select jsonb_build_object('id', pg_temp.u(n), 'project', pg_temp.u(p), 'kind', 'Time', 'label', 'Work ' || n, 'day', '2026-03-10', 'minutes', 120, 'sell', 95) || more
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'milestone1437-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 7) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address) values
  (pg_temp.u(101), 'Milestones 1437', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"invoicing": true, "standaloneInvoicing": true, "projectTime": true, "projectSchedule": true, "projectMilestones": true}',
   '{"co_owner": ["issueInvoices"], "admin": ["viewFinances"], "member": ["recordProjectTime"]}', 'vat_registered', 'FR40303265045', '30326504500014',
   '4 avenue de Castelnau', 'Pézenas', '34120', '4 avenue de Castelnau, 34120 Pézenas'),
  (pg_temp.u(102), 'Milestones 1437 elsewhere', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(5), '{"standaloneInvoicing": true, "projectMilestones": true}', '{}',
   'not_subject', '', '', '', '', '', '');
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
-- 201 the owner, 202 a co-owner who invoices, 203 sees the finances and may not invoice, 204 on the team of project 401, 205 another
-- business, 206 the customer, 207 on the team of project 402
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, co_owner, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'none', 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, true, 'none', 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'none', 'active', '2026-01-01'),
  (pg_temp.u(205), pg_temp.u(102), pg_temp.u(5), true, true, 'none', 'active', '2026-01-01'),
  (pg_temp.u(206), pg_temp.u(101), pg_temp.u(6), false, false, 'none', 'active', '2026-01-01'),
  (pg_temp.u(207), pg_temp.u(101), pg_temp.u(7), false, false, 'none', 'active', '2026-01-01');
insert into public.profiles (id, display_name, street, postal_code, city, country_code) values (pg_temp.u(6), 'Ada Payer', '1 rue Haute', '34120', 'Pézenas', 'FR')
  on conflict (id) do update set display_name = excluded.display_name, street = excluded.street, postal_code = excluded.postal_code,
    city = excluded.city, country_code = excluded.country_code;
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from) values
  (pg_temp.u(301), pg_temp.u(101), 'Standard', 20, 'S', true, true, '2000-01-01');
insert into public.freelance_projects (id, workspace_id, customer, title, starts, ends)
select pg_temp.u(400 + n), pg_temp.u(101), pg_temp.u(206), 'Project ' || n, '2026-01-05', '2099-12-31' from generate_series(1, 9) n;
insert into public.project_entries (id, workspace_id, project, kind, label, worker, day, minutes, sell) values
  (pg_temp.u(801), pg_temp.u(101), pg_temp.u(401), 'Partner', 'Carpenter', pg_temp.u(204), '2026-01-05', 60, 80),
  (pg_temp.u(802), pg_temp.u(101), pg_temp.u(402), 'Partner', 'Painter', pg_temp.u(207), '2026-01-05', 60, 70);

-- ── how much is delivered ──
select is(pg_temp.told(401), 'none', 'without milestones no percentage');
select is(pg_temp.fresh(501, 401, 20, '{"due": "2026-04-01"}') || pg_temp.fresh(502, 401, 30, '{"due": "2026-03-01"}') || pg_temp.fresh(503, 401, 50),
  '{"revision": 1}{"revision": 1}{"revision": 1}', 'three milestones of the weights 20, 30 and 50');
select is(pg_temp.told(401), '0 502 2026-03-01', 'nothing is delivered, and the earliest day comes next');
select is(pg_temp.does(1, 'achieve', 501), '{"revision": 2}', 'the first is achieved');
select is(pg_temp.told(401), '20 502 2026-03-01', 'that is 20 percent');
select is(pg_temp.does(1, 'achieve', 502, '{"day": "2026-03-02"}'), '{"revision": 2}', 'the second is achieved');
select is(pg_temp.told(401), '50 503', 'that is 50 percent, and one without a day comes last');
select is(pg_temp.does(1, 'archive', 503) || pg_temp.told(401), '{"revision": 2}100', 'an archived one that was never achieved does not count');
select is(pg_temp.does(1, 'archive', 501) || pg_temp.told(401), '{"revision": 3}100', 'an archived one that was achieved still does');
select is(pg_temp.does(1, 'restore', 503) || pg_temp.told(401), '{"revision": 3}50 503', 'restored, it counts again');
select is(pg_temp.fresh(504, 402, 2) || pg_temp.fresh(505, 402, 1) || pg_temp.does(1, 'achieve', 504) || pg_temp.told(402), '{"revision": 1}{"revision": 1}{"revision": 2}66 505', 'two thirds are 66 percent, never rounded up');

-- ── a fixed price ──
select is(pg_temp.fresh(511, 403, 1, '{"title": "Workshop", "amount": 2160}'), '{"revision": 1}', 'a milestone for 2,160.00');
select is(pg_temp.got(1, 'add', pg_temp.hours(610 + n, 403, jsonb_build_object('milestone', pg_temp.u(511)))), '{}', 'two of twelve hours under it, ' || n) from generate_series(1, 6) n;
select is(pg_temp.under(511), '6 0', 'none of them is billable');
select is(pg_temp.got(1, 'invoice', jsonb_build_object('project', pg_temp.u(403), 'request_id', pg_temp.u(901))), 'DKG11 {"field": "entries", "reason": "none_open"}', 'nothing is offered for an invoice');
select is(pg_temp.got(1, 'add', pg_temp.hours(617, 403, jsonb_build_object('milestone', pg_temp.u(511), 'extra', true, 'minutes', 60))), '{}', 'one hour is an extra');
select is(pg_temp.under(511), '7 1', 'and it is billable');
select is(pg_temp.does(1, 'achieve', 511, '{"day": "2026-03-20", "expected_revision": 1}'), '{"revision": 2}', 'the workshop is achieved');
select is(pg_temp.does(1, 'achieve', 511, '{"day": "2026-03-20", "expected_revision": 1}'), '{"replayed": true}', 'the same request again');
select is(pg_temp.does(2, 'achieve', 511), '{"replayed": true}', 'and somebody else achieving it again');
select is(pg_temp.under(511), '8 2 2160', 'leave one line of 2,160.00');
select is((select concat_ws(' ', label, day, billable, quantity) from public.project_entries where milestone = pg_temp.u(511) and kind = 'Sale'), 'Workshop 2026-03-20 t', 'called as the milestone, on the day it was achieved');
create temporary table line as select id from public.project_entries where milestone = pg_temp.u(511) and kind = 'Sale';
select is(pg_temp.got(1, 'remove', jsonb_build_object('project', pg_temp.u(403), 'id', (select id from line))),
  'DKG11 ' || jsonb_build_object('field', 'id', 'reason', 'milestone_line', 'way', 'reopen', 'milestone', pg_temp.u(511))::text, 'the line is not taken out by hand');
select is(pg_temp.got(1, 'set_milestone', jsonb_build_object('project', pg_temp.u(403), 'id', (select id from line), 'milestone', null)),
  'DKG11 ' || jsonb_build_object('field', 'id', 'reason', 'milestone_line', 'way', 'reopen', 'milestone', pg_temp.u(511))::text, 'nor moved elsewhere');
select is(pg_temp.got(1, 'set_billable', jsonb_build_object('project', pg_temp.u(403), 'id', (select id from line), 'billable', b)), '{}', 'whether it is invoiced stays a choice') from (values (false), (true)) x(b);
select is(pg_temp.does(1, 'reopen', 511), '{"revision": 3}', 'reopened while its line is ready');
select is(pg_temp.under(511) || ' ' || pg_temp.reads(511, 403), '7 1 planned', 'the line is gone');
select is(pg_temp.does(1, 'reopen', 511), '{"replayed": true}', 'reopened twice is reopened');
select is(pg_temp.does(1, 'achieve', 511, '{"day": "2026-03-21"}'), '{"revision": 4}', 'achieved again');
select is(pg_temp.does(1, 'save', 511, '{"title": "Workshop A", "amount": 2200}'), '{"revision": 5}', 'while the line is ready the price may change');
select is((select concat_ws(' ', label, day, trim_scale(sell)) from public.project_entries where id = (select id from line)), 'Workshop A 2026-03-21 2200', 'and the same line follows');

-- the invoice a person makes of it equals the one a person types with the same facts
create temporary table made as select pg_temp.got(1, 'invoice', jsonb_build_object('project', pg_temp.u(403), 'request_id', pg_temp.u(902), 'entries', jsonb_build_array(l.id)))::jsonb a from line l;
select is((select jsonb_array_length(a -> 'lines') from made), 1, 'the person makes an invoice of the line');
create temporary table typed as select (public.save_standalone_invoice_draft_v1(pg_temp.u(101), null, null, pg_temp.u(206), '2026-03-21', null, '', '',
  '[{"description": "Project 3 · Workshop A", "quantity": "1", "unit_price": "2200.00", "basis": "net", "base_quantity": "1", "supply": "general", "sells": "service",
     "unit": {"code": "piece", "label": "pc", "un_ece_code": "C62"}}]') ->> 'draft_id')::uuid id;
create function pg_temp.lines(draft uuid) returns jsonb language sql stable as $f$
  select jsonb_agg(l - 'line_id' order by o) from public.standalone_invoice_drafts d cross join jsonb_array_elements(d.lines) with ordinality x(l, o) where d.id = draft
$f$;
create function pg_temp.preview(draft uuid) returns jsonb language sql volatile as $f$
  select regexp_replace(public.preview_standalone_invoice_v1(workspace_id, id, revision)::text, '"line_id": "[^"]+"', '"line_id": ""', 'g')::jsonb
    from public.standalone_invoice_drafts where id = draft
$f$;
do $$ begin update public.standalone_invoice_drafts set due_on = public.workspace_today(workspace_id) + 30 where workspace_id = pg_temp.u(101); end $$;
select is(pg_temp.lines((a ->> 'draft_id')::uuid), pg_temp.lines(t.id), 'its line is the one a person types') from made, typed t;
select is(pg_temp.preview((a ->> 'draft_id')::uuid), pg_temp.preview(t.id), 'and so is every amount, the VAT too') from made, typed t;
select is(pg_temp.preview(t.id) #>> '{preview,lines,0,commercial,amounts,net_minor}', '220000', 'which is 2,200.00 before VAT') from typed t;
select is(pg_temp.reads(511, 403), 'achieved in_review', 'the milestone says that its line is in review');
select is(pg_temp.does(1, 'reopen', 511), 'DKG11 {"field": "id", "state": "in_review", "reason": "not_ready"}', 'it is not reopened now');
select is(pg_temp.does(1, 'save', 511, '{"amount": 5}'), 'DKG11 {"field": "amount", "reason": "line_in_review"}', 'nor its price changed');
select is(pg_temp.does(1, 'save', 511, '{"needs_acceptance": true}'), 'DKG11 {"field": "amount", "reason": "line_in_review"}', 'nor whether it is accepted');
select is(pg_temp.does(1, 'save', 511, '{"title": "Workshop B", "weight": 3, "due": "2026-05-01"}'), '{"revision": 6}', 'title, weight and day may');
do $$ begin alter table public.standalone_invoice_drafts disable trigger user;
  update public.standalone_invoice_drafts set status = 'issued' where id = (select (a ->> 'draft_id')::uuid from made);
  alter table public.standalone_invoice_drafts enable trigger user; end $$;
select is(pg_temp.does(1, 'reopen', 511), 'DKG11 {"field": "id", "state": "invoiced", "reason": "not_ready"}', 'after the issue it stays achieved');
select is(pg_temp.does(1, 'save', 511, '{"amount": null}'), 'DKG11 {"field": "amount", "reason": "line_invoiced"}', 'and its price stays');

-- ── the customer's acceptance ──
select is(pg_temp.fresh(521, 404, 1, '{"amount": 500, "needs_acceptance": true}'), '{"revision": 1}', 'a milestone the customer accepts');
select is(pg_temp.does(1, 'accept', 521), 'DKG11 {"field": "id", "reason": "not_achieved"}', 'nobody accepts what is not achieved');
select is(pg_temp.does(1, 'achieve', 521, '{"day": "2026-03-10"}'), '{"revision": 2}', 'achieved');
select is(pg_temp.reads(521, 404) || ' ' || pg_temp.under(521) || ' ' || pg_temp.told(404), 'awaiting 0 0 100', 'it waits, has no line, and counts as delivered');
select is(pg_temp.got(1, 'close_project', jsonb_build_object('project', pg_temp.u(404))),
  'DKG11 {"field": "project", "ready": 0, "reason": "open_work", "awaiting": 0, "in_review": 0, "milestones": 1}', 'the project does not close while it waits');
select is(pg_temp.does(1, 'accept', 521, '{"day": "2026-03-09"}'), 'DKG11 {"field": "day", "reason": "before_achieved"}', 'nor is it accepted before it was achieved');
select is(pg_temp.does(1, 'accept', 521, '{"day": "2026-03-12", "accepted_by": " Ada Payer ", "accepted_reference": "Mail of 12 March"}'), '{"revision": 3}', 'accepted, with a name and a reference');
select is(pg_temp.does(1, 'accept', 521), '{"replayed": true}', 'accepted twice is accepted');
select is((select concat_ws(' ', x.day, m.accepted_by, m.accepted_reference) from public.project_milestones m join public.project_entries x on x.milestone = m.id where m.id = pg_temp.u(521)),
  '2026-03-12 Ada Payer Mail of 12 March', 'one line, on the day of acceptance');
select is(pg_temp.reads(521, 404) || ' ' || pg_temp.under(521), 'accepted ready 1 1 500', 'which is ready');
select is(pg_temp.fresh(522, 404, 1) || pg_temp.does(1, 'achieve', 522) || pg_temp.does(1, 'accept', 522), '{"revision": 1}{"revision": 2}DKG11 {"field": "id", "reason": "no_acceptance_needed"}', 'one that needs no acceptance takes none');
select is(pg_temp.does(1, 'archive', 521) || pg_temp.reads(521, 404), '{"revision": 4}archived ready', 'archived, its open line is still offered');
select is(pg_temp.does(1, 'archive', 521), '{"replayed": true}', 'archived twice is archived');
select is(jsonb_array_length(pg_temp.got(1, 'invoice', jsonb_build_object('project', pg_temp.u(404), 'request_id', pg_temp.u(903)))::jsonb -> 'lines'), 1, 'and goes on an invoice');

-- ── work goes under a milestone ──
select is(pg_temp.fresh(531, 405, 1) || pg_temp.fresh(532, 405, 1, '{"amount": 300}') || pg_temp.fresh(533, 405, 1) || pg_temp.does(1, 'archive', 533), '{"revision": 1}{"revision": 1}{"revision": 1}{"revision": 2}', 'one without a price, one with, one archived');
select is(pg_temp.got(1, 'add', pg_temp.hours(631, 405, jsonb_build_object('milestone', pg_temp.u(m)))), wants, who) from (values
  (1, 533, 'DKG11 {"field": "milestone", "reason": "archived"}', 'an archived one takes no work'),
  (2, 511, 'DKG11 {"field": "milestone", "reason": "unknown"}', 'one of another project is unknown'),
  (3, 531, '{}', 'hours under one without a price')) x(o, m, wants, who) order by o;
create function pg_temp.moves(n int, m int, more jsonb default '{}') returns text language sql volatile as $f$
  select pg_temp.got(1, 'set_milestone', jsonb_build_object('project', pg_temp.u(405), 'id', pg_temp.u(n), 'milestone', pg_temp.u(m)) || more)
$f$;
create function pg_temp.lies(n int) returns text language sql volatile as $f$
  select concat_ws(' ', coalesce(right(milestone::text, 3), 'none'), billable) from public.project_entries where id = pg_temp.u(n)
$f$;
select is(pg_temp.lies(631), '531 t', 'are billable');
select is(pg_temp.moves(631, 532) || pg_temp.lies(631), '{}532 f', 'moved under a price they are not');
select is(pg_temp.moves(631, 532), '{"replayed": true}', 'moved twice is moved');
select is(pg_temp.moves(631, 532, '{"extra": true}') || pg_temp.lies(631), '{}532 t', 'unless they are an extra');
select is(pg_temp.moves(631, 532, '{"extra": false}') || pg_temp.moves(631, null) || pg_temp.lies(631), '{}{}none t', 'taken out they are billable again');
select is(pg_temp.moves(631, 533), 'DKG11 {"field": "milestone", "reason": "archived"}', 'not under an archived one');
select is(pg_temp.moves(631, 511), 'DKG11 {"field": "milestone", "reason": "unknown"}', 'nor under one of another project');
select is(pg_temp.moves(699, 531), 'DKG11 {"field": "id", "reason": "unknown"}', 'an entry nobody knows');
select is(pg_temp.moves(631, 531) || pg_temp.does(1, 'save', 531, '{"amount": 700}') || pg_temp.lies(631), '{}{"revision": 2, "not_billable": 1}531 f', 'a price set later says how many hours it holds');
select is(pg_temp.got(1, 'add', pg_temp.hours(632, 405)) || (pg_temp.got(1, 'invoice', jsonb_build_object('project', pg_temp.u(405), 'request_id', pg_temp.u(904)))::jsonb ? 'draft_id')::text
  || pg_temp.moves(632, 531), '{}trueDKG11 {"field": "id", "state": "in_review", "reason": "not_ready"}', 'work on a draft stays where it is');
select is(pg_temp.got(1, 'add', jsonb_build_object('id', pg_temp.u(633), 'project', pg_temp.u(405), 'kind', 'Event', 'label', 'Visit', 'day', '2026-03-11', 'minutes', 60, 'milestone', pg_temp.u(532)))
  || pg_temp.got(1, 'convert', pg_temp.hours(633, 405, '{"day": "2026-03-11"}')) || pg_temp.lies(633), '{}{}532 f', 'an event keeps its milestone when it becomes time, also by an app that knows none');
-- a member's own time gets there by the person who invoices
select is(pg_temp.got(4, 'add', (pg_temp.hours(641, 401) - 'sell') || jsonb_build_object('milestone', pg_temp.u(503))), '{}', 'a member records time and names a milestone');
select is(pg_temp.lies(641), 'none t', 'which is not read');
select is(pg_temp.got(1, 'set_milestone', jsonb_build_object('project', pg_temp.u(401), 'id', pg_temp.u(641), 'milestone', pg_temp.u(503))),
  'DKG11 {"field": "id", "state": "awaiting", "reason": "not_ready"}', 'while it waits it goes nowhere');
do $$ begin perform pg_temp.act_as(1); perform public.respond_to_event((select event from public.project_entries where id = pg_temp.u(641)), true); end $$;
select is(pg_temp.got(1, 'set_milestone', jsonb_build_object('project', pg_temp.u(401), 'id', pg_temp.u(641), 'milestone', pg_temp.u(503))) || pg_temp.lies(641), '{}503 t', 'accepted, it does');
select is(pg_temp.got(4, 'set_milestone', jsonb_build_object('project', pg_temp.u(401), 'id', pg_temp.u(641), 'milestone', null)), 'P0001 admins may not issue invoices here', 'the member does not move it');
-- one accepted and one waiting entry: reading changes neither
select is(pg_temp.got(4, 'add', pg_temp.hours(642, 401) - 'sell'), '{}', 'a second time waits');
create temporary table before as select id, to_jsonb(x) x from public.project_entries x where project = pg_temp.u(401);
do $$ begin perform pg_temp.got(1, op, jsonb_build_object('project', pg_temp.u(401))) from unnest(array['overview', 'milestones', 'entries']) op; end $$;
select is((select count(*) from before b join public.project_entries x on x.id = b.id and to_jsonb(x) = b.x), (select count(*) from before), 'opening the project changes nothing');

-- ── what is refused ──
select is(pg_temp.fresh(541, 406, 1, more), 'DKG11 ' || wants, who) from (values
  (1, '{"title": " "}'::jsonb, '{"field": "title", "reason": "missing"}', 'a title'),
  (2, jsonb_build_object('title', repeat('x', 181)), '{"field": "title", "reason": "too_long"}', 'of 180 characters at most'),
  (3, '{"weight": null}', '{"field": "weight", "reason": "missing"}', 'a weight'),
  (4, '{"weight": 0}', '{"field": "weight", "reason": "not_positive"}', 'over 0'),
  (5, '{"weight": 1001}', '{"field": "weight", "reason": "too_large"}', 'up to 1000'),
  (6, '{"weight": 1.5}', '{"field": "weight", "digits": 0, "reason": "precision"}', 'and whole'),
  (7, '{"amount": 0}', '{"field": "amount", "reason": "not_positive"}', 'an amount over 0'),
  (8, '{"amount": 1.234}', '{"field": "amount", "digits": 2, "reason": "precision"}', 'in the places of the currency'),
  (9, '{"amount": 99999999999}', '{"field": "amount", "reason": "too_large"}', 'that a line can hold'),
  (10, '{"due": "2026-01-04"}', '{"field": "day", "reason": "outside_project"}', 'a day inside the project'),
  (11, jsonb_build_object('project', pg_temp.u(499)), '{"field": "project", "reason": "unknown"}', 'a project that exists')) x(o, more, wants, who) order by o;
select is(pg_temp.fresh(541, 406, 1, '{"amount": 10}') || pg_temp.fresh(541, 406, 1, '{"amount": 10, "expected_revision": null}'), '{"revision": 1}{"replayed": true}', 'saved twice is one milestone');
select is(pg_temp.fresh(541, 406, 2, '{"expected_revision": null}'), 'DKG30 this request id already holds another request', 'its id with other content');
select is(pg_temp.does(1, 'save', 541, '{"title": "Mine"}') || pg_temp.does(2, 'save', 541, '{"title": "Theirs", "expected_revision": 1}'), '{"revision": 2}DK409 {"reason": "milestone_changed"}', 'two people edit one: the second is told');
select is((select title || ' ' || revision from public.project_milestones where id = pg_temp.u(541)), 'Mine 2', 'and nothing is merged');
select is(pg_temp.does(1, 'achieve', 541, '{"expected_revision": null}'), 'DKG11 {"field": "expected_revision", "reason": "missing"}', 'a change names the state it was read in');
select is(pg_temp.does(1, 'achieve', 541, '{"day": "2099-01-01"}'), 'DKG11 {"field": "day", "reason": "in_future"}', 'nothing is achieved in the future');
select is(pg_temp.does(1, 'achieve', 541, '{"day": "2026-01-04"}'), 'DKG11 {"field": "day", "reason": "outside_project"}', 'nor, with a price, outside the project');
select is(pg_temp.does(1, 'burn', 541), 'DKG11 {"field": "op", "reason": "invalid"}', 'an operation nobody knows');
select is(pg_temp.does(1, 'achieve', 599), 'DKG11 {"field": "id", "reason": "unknown"}', 'a milestone nobody knows');
select is(pg_temp.does(1, 'archive', 541) || pg_temp.does(1, op, 541), '{"revision": 3}DKG11 {"field": "id", "reason": "archived"}', 'archived, no ' || op) from (values ('achieve')) x(op);
select is(pg_temp.does(1, 'restore', 541) || pg_temp.does(1, 'remove', 541) || pg_temp.does(1, 'remove', 541), '{"revision": 4}{}{"replayed": true}', 'one nobody used is taken out, once');
select is((select count(*) from public.project_milestone_changes where milestone = pg_temp.u(541)), 0::bigint, 'with what was kept of it');
select is(pg_temp.does(1, 'remove', 531), 'DKG11 {"way": "archive", "field": "id", "reason": "in_use"}', 'one with work under it is not');
select is(pg_temp.fresh(542, 406, 1) || pg_temp.does(1, 'achieve', 542) || pg_temp.does(1, 'reopen', 542) || pg_temp.does(1, 'remove', 542),
  '{"revision": 1}{"revision": 2}{"revision": 3}DKG11 {"way": "archive", "field": "id", "reason": "in_use"}', 'nor one that was achieved once');

-- ── a closed project ──
select is(pg_temp.fresh(551, 407, 1) || pg_temp.got(1, 'close_project', jsonb_build_object('project', pg_temp.u(407))), '{"revision": 1}{}', 'a planned milestone does not keep a project open');
select is(pg_temp.does(1, op, 551, more), 'DKG11 {"field": "project", "reason": "closed"}', 'closed, no ' || op) from (values ('save', '{"weight": 2}'::jsonb), ('achieve', '{}'), ('remove', '{}')) x(op, more);
select is(pg_temp.does(1, 'archive', 551) || pg_temp.does(1, 'restore', 551), '{"revision": 2}{"revision": 3}', 'archive and restore stay');

-- ── what is kept, and who may ──
select is((select string_agg(what || ' ' || revision || ' ' || changes::text, '; ' order by revision) from public.project_milestone_changes where milestone = pg_temp.u(504)),
  'save 1 {"title": {"to": "Milestone 504", "from": null}, "weight": {"to": 2, "from": null}, "needs_acceptance": {"to": false, "from": null}}; achieve 2 '
  || jsonb_build_object('achieved_on', jsonb_build_object('from', null, 'to', public.workspace_today(pg_temp.u(101))))::text, 'each change is kept with its values');
select is((select count(*) from public.project_milestone_changes where milestone = pg_temp.u(504) and created_by_user = pg_temp.u(1)), 2::bigint, 'and with who made it');
select throws_ok($q$update public.project_milestone_changes set what = 'x' where milestone = pg_temp.u(504)$q$, 'DKG11', null, 'nobody rewrites one');
select throws_ok($q$delete from public.project_milestone_changes where milestone = pg_temp.u(504)$q$, 'DKG11', null, 'nor takes one out');
select is(has_table_privilege(r, t, 'select,insert,update,delete'), false, r || ' has no right on ' || t) from unnest(array['anon', 'authenticated']) r, unnest(array['public.project_milestones', 'public.project_milestone_changes']) t;
select is(pg_temp.does(n, 'archive', 505, '{}', more), 'DKN01 not allowed', who) from (values
  (1, 3, '{}'::jsonb, 'who sees the finances and may not invoice'), (2, 4, '{}', 'a member on another team'), (3, 7, '{}', 'a member on the team'),
  (4, 5, '{}', 'another business'), (5, 6, '{}', 'a member on no team'), (6, 1, '{"client_id": "assistant"}', 'an assistant')) x(o, n, more, who) order by o;
select is(pg_temp.does(2, 'archive', 505), '{"revision": 2}', 'control: a co-owner who may invoice');
select is(left(pg_temp.got(n, 'milestones', jsonb_build_object('project', pg_temp.u(402))), 5), 'P0001', 'who does not read the entries does not read the milestones, ' || n) from unnest(array[3, 5, 7]) n;
select is(pg_temp.got(1, 'milestones', jsonb_build_object('project', pg_temp.u(402)), '{"client_id": "assistant"}'), pg_temp.got(1, 'milestones', jsonb_build_object('project', pg_temp.u(402))), 'an assistant reads them as the person does');

-- ── what the readers answer ──
select is(pg_temp.got(1, 'milestones', jsonb_build_object('project', pg_temp.u(404)))::jsonb #> '{milestones,0}' #- '{line,draft}',
  jsonb_build_object('id', pg_temp.u(521), 'title', 'Milestone 521', 'weight', 1, 'amount', 500, 'needs_acceptance', true, 'state', 'archived', 'achieved_on', '2026-03-10',
   'accepted_on', '2026-03-12', 'accepted_by', 'Ada Payer', 'accepted_reference', 'Mail of 12 March', 'archived_on', public.workspace_today(pg_temp.u(101)), 'revision', 4,
   'line', jsonb_build_object('id', (select id from public.project_entries where milestone = pg_temp.u(521)), 'state', 'in_review')), 'a milestone with its line');
create function pg_temp.names(answer jsonb) returns text language sql immutable as $f$
  select string_agg(right(x ->> 'milestone', 3), ' ' order by x ->> 'milestone') from jsonb_array_elements(answer -> 'entries') x
$f$;
select is(pg_temp.names(pg_temp.got(1, 'entries', jsonb_build_object('project', pg_temp.u(405)))::jsonb), '531 532', 'the entries name their milestone');
select is(pg_temp.names(pg_temp.got(1, 'list')::jsonb), null, 'the list an older app reads does not');
select is(pg_temp.got(1, 'dated', '{"from": "2026-02-28T23:00:00Z", "to": "2026-04-30T22:00:00Z", "whole_days": true}')::jsonb -> 'milestones',
  jsonb_build_array(jsonb_build_object('id', pg_temp.u(502), 'project', pg_temp.u(401), 'title', 'Milestone 502', 'due', '2026-03-01', 'state', 'achieved')), 'the days asked for hold their milestones, not the archived one');
select is(pg_temp.got(1, 'dated', '{"from": "2026-02-28T23:00:00Z", "to": "2026-04-30T22:00:00Z"}')::jsonb ? 'milestones', false, 'an app that asks for hours gets none');
create function pg_temp.schedule() returns jsonb language plpgsql as $f$ begin perform pg_temp.act_as(1);
  return public.project_schedule_v1(pg_temp.u(101), 'read', jsonb_build_object('project', pg_temp.u(401))); end $f$;
select is((select string_agg(right(x ->> 'id', 3) || ' ' || (x ->> 'state'), ', ') from jsonb_array_elements(pg_temp.schedule() -> 'milestones') x), '502 achieved, 503 planned', 'the schedule reads them too');

-- ── the function turned off, and on again ──
create temporary table held as select count(*) n from public.project_milestones;
do $$ begin update public.workspaces set feature_flags = feature_flags || '{"projectMilestones": false}' where id = pg_temp.u(101); end $$;
select is(pg_temp.does(1, op, 503), 'DKN01 {"reason": "feature"}', 'off, no ' || op) from unnest(array['save', 'achieve', 'accept', 'reopen', 'archive', 'restore', 'remove']) op;
select is(pg_temp.got(1, 'milestones', jsonb_build_object('project', pg_temp.u(401))), 'DKN01 {"reason": "feature"}', 'nor are they read');
select is(pg_temp.moves(631, null), 'DKN01 {"reason": "feature"}', 'nor is work moved');
select is(pg_temp.got(1, 'add', pg_temp.hours(651, 401, jsonb_build_object('milestone', pg_temp.u(503)))), 'DKN01 {"reason": "feature"}', 'nor added under one');
select is(pg_temp.told(401), 'none', 'the overview says nothing of them');
select is(pg_temp.schedule() ? 'milestones' or pg_temp.got(1, 'dated', '{"from": "2026-02-28T23:00:00Z", "to": "2026-04-30T22:00:00Z", "whole_days": true}')::jsonb ? 'milestones'
  or pg_temp.names(pg_temp.got(1, 'entries', jsonb_build_object('project', pg_temp.u(405)))::jsonb) is not null, false, 'nor do the schedule, the days and the entries');
select is(pg_temp.got(1, 'add', pg_temp.hours(652, 401)), '{}', 'work without one goes on');
do $$ begin update public.workspaces set feature_flags = feature_flags || '{"projectMilestones": true}' where id = pg_temp.u(101); end $$;
select is((select n from held), (select count(*) from public.project_milestones), 'every milestone was kept');
select is(pg_temp.told(401), '50 503', 'on again, all is there');

select * from finish();
rollback;
