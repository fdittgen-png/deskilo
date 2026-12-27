-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What becomes of the time a member recorded: accepted, declined with or without words, left for seven days, taken back, corrected and
-- sent again, or taken out. Nobody decides their own; who reads the request is the member and who may decide it; while it waits, the
-- issuer can neither invoice nor change nor remove it, and the project does not close. A decline of any kind of request keeps its
-- words. A rule that leaves somebody's request without a decider is short. Rolled back.
begin;
select plan(78);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00001414' || lpad(n::text, 4, '0'))::uuid;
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
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'time1414-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 9) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Time 1414', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"standaloneInvoicing": true, "purchases": true, "projectTime": true}',
   '{"co_owner": ["issueInvoices"], "admin": ["viewFinances"], "member": ["recordProjectTime"]}'),
  (pg_temp.u(102), 'Elsewhere 1414', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(8), '{"standaloneInvoicing": true, "projectTime": true}', '{}');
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

-- what a member reads of one of their entries: how far it is and why
create function pg_temp.mine(n int, entry int) returns text language sql volatile as $f$
  select concat_ws(' ', x ->> 'state', x ->> 'minutes', x ->> 'reason') from jsonb_array_elements(pg_temp.got(n, 'mine')::jsonb -> 'entries') x where x ->> 'id' = pg_temp.u(entry)::text
$f$;
do $$ begin
  for n in 501..512 loop
    if pg_temp.got(3, 'add', pg_temp.hours(n)) <> '{}' then raise exception 'the setup failed'; end if;
  end loop;
end $$;
select is(pg_temp.decided(6, 501, true), 'DKN01', 'an administrator who neither invoices nor is named in a rule decides nothing');
insert into public.validation_policies (workspace_id, event_type, required_count, admins_may_validate, owner_required, validator_scope, sequential, eligible_admin_ids)
values (pg_temp.u(101), 'project_time', 1, true, false, 'admins', false, array[pg_temp.u(206)]);

-- ── what the issuer meets while time waits ──
select is(pg_temp.got(1, op, pg_temp.at(501, more)), 'DKG11 {"field": "id", "state": "awaiting", "reason": "not_ready"}', 'the issuer waits too: ' || op)
  from (values ('set_billable', '{"billable": false}'::jsonb), ('remove', '{}'), ('bill', '{}')) c(op, more);
select is(pg_temp.got(1, 'invoice', pg_temp.at(1, jsonb_build_object('request_id', pg_temp.u(901), 'entries', jsonb_build_array(pg_temp.u(501))))),
  'DKG11 ' || jsonb_build_object('field', 'entries', 'reason', 'not_ready', 'entries', jsonb_build_array(jsonb_build_object('id', pg_temp.u(501), 'state', 'awaiting')))::text, 'chosen for an invoice it is named');
select is(pg_temp.got(1, 'close_project', pg_temp.at(1)), 'DKG11 {"field": "project", "ready": 0, "reason": "open_work", "awaiting": 12, "in_review": 0}', 'the project does not close');
select is((select string_agg(distinct x ->> 'state', ' ') || ' ' || count(*) from jsonb_array_elements(pg_temp.got(1, 'list', '{"states": true}')::jsonb -> 'entries') x where x ->> 'kind' = 'Time'),
  'awaiting 12', 'who asks for the states reads what waits');
select is((select count(*)::int from jsonb_array_elements(pg_temp.got(1, 'list', '{"states": true}')::jsonb -> 'entries') x where x ?| array['review', 'event']), 0, 'and nothing else of it');
select is((select count(*)::int from jsonb_array_elements(public.me_calendar_page(pg_temp.u(1), '2026-03-10', '2026-03-11', null, null, 500) -> 'items') i where i ->> 'title' like 'Work%'), 0, 'the owner''s calendar does not show it');
select is((select count(*)::int from jsonb_array_elements(public.me_calendar_page(pg_temp.u(3), now() - interval '1 day', now() + interval '1 day', null, null, 500) -> 'items') i
  where i ->> 'kind' = 'request' and i ->> 'title' = '' and i -> 'about' = '{"type": "project_time", "action": "submitted"}'), 12, 'the member''s calendar shows what they asked');

-- ── who decides, and who reads ──
select is(pg_temp.decided(n, 501, true), wants, who) from (values (1, 3, 'DKN01', 'the member does not decide their own request'), (2, 7, 'DKN01', 'nor a colleague'),
  (3, 8, 'DKN01 {"reason": "member"}', 'nor another business')) c(o, n, wants, who) order by o;
create function pg_temp.reads(n int, entry int) returns text language plpgsql as $f$
declare
  ev uuid := (select event from public.project_entries where id = pg_temp.u(entry));
  told text;
begin
  perform pg_temp.act_as(n);
  set local role authenticated;
  select (select count(*) from public.events where id = ev) || ' ' || (select count(*) from public.event_decisions where event_id = ev and reason is not null) into told;
  reset role;
  return told;
end
$f$;
select is(pg_temp.decided(6, 501, false, E'  Two hours, not four.\n '), 'rejected', 'an administrator the rule names declines, and says why');
select is(pg_temp.reads(n, 501), wants, who) from (values (1, 3, '1 1', 'the member reads the request and the words'), (2, 1, '1 1', 'so does the owner'),
  (3, 6, '1 1', 'and who decided'), (4, 7, '0 0', 'a colleague reads neither'), (5, 8, '0 0', 'nor another business')) c(o, n, wants, who) order by o;
select is(pg_temp.mine(3, 501), 'returned 120 Two hours, not four.', 'the entry is back with the words');
select is(pg_temp.totals(), '0 0 0', 'and counts nowhere');
select is(pg_temp.decided(1, 501, true), 'DKD01', 'a second decision comes too late');
select is(pg_temp.decided(6, 502, false, words), 'DKG11 ' || wants, what) from (values (1, '', '{"field": "reason", "reason": "missing"}', 'a decline that wants to say why says it'),
  (2, E' \n ', '{"field": "reason", "reason": "missing"}', 'blanks are no words'), (3, repeat('x', 501), '{"most": 500, "field": "reason", "reason": "too_long"}', 'nor 501 characters')) c(o, words, wants, what) order by o;
select is(pg_temp.stands(502), 'awaiting 120 203 80', 'a refused decline decides nothing');
select is(pg_temp.decided(1, 502, false), 'rejected', 'without words an older app declines as before');
select is(pg_temp.mine(3, 502), 'returned 120', 'and the member reads none');

-- ── corrected and sent again, taken back, taken out ──
select is(pg_temp.got(3, 'submit', pg_temp.at(501, '{"minutes": 0}')), 'DKG11 {"field": "minutes", "reason": "not_positive"}', 'a correction is checked like new time');
select is(pg_temp.got(3, 'submit', pg_temp.at(501, '{"minutes": 90, "label": "Shelves", "sell": 500}')), '{}', 'the member corrects and sends again');
select is(pg_temp.stands(501), 'awaiting 90 203 80', 'it waits with the new length');
select is((select e.payload ->> 'minutes' || ' ' || (e.payload ->> 'description') || ' ' || e.status from public.events e join public.project_entries x on x.event = e.id where x.id = pg_temp.u(501)),
  '90 Shelves pending', 'on a new request');
select is(pg_temp.got(3, 'submit', pg_temp.at(501, '{"minutes": 90, "label": "Shelves"}')), '{"replayed": true}', 'the same again is sent once');
select is(pg_temp.got(3, 'submit', pg_temp.at(501, '{"minutes": 30}')), 'DKG11 {"field": "id", "state": "awaiting", "reason": "not_ready"}', 'another correction waits until it is back');
select is(pg_temp.got(3, 'remove', pg_temp.at(501)), 'DKG11 {"field": "id", "state": "awaiting", "reason": "not_ready"}', 'nor is it taken out while it waits');
select is(pg_temp.got(3, 'withdraw', pg_temp.at(501)), '{}', 'the member takes it back');
select is(pg_temp.mine(3, 501), 'returned 90', 'and has it again');
select is(pg_temp.got(3, 'withdraw', pg_temp.at(501)), '{"replayed": true}', 'taking it back again changes nothing');
select is(pg_temp.decided(1, 501, true), 'DKD01', 'a request that was taken back is not accepted');
select is(pg_temp.got(1, 'set_billable', pg_temp.at(501, '{"billable": false}')), 'DKG11 {"field": "id", "state": "returned", "reason": "not_ready"}', 'returned time is not the issuer''s to change');
select is(pg_temp.got(7, 'remove', pg_temp.at(501)), 'DKN01 {"reason": "team"}', 'another member does not take it out');
select is(pg_temp.got(3, 'remove', pg_temp.at(501)), '{}', 'the member takes it out');
select is(pg_temp.got(3, 'remove', pg_temp.at(501)), '{"replayed": true}', 'once');
select is(pg_temp.got(3, 'submit', pg_temp.at(501)), 'DKG11 {"field": "id", "reason": "unknown"}', 'and then it is not there to send');
select is(pg_temp.got(1, 'remove', pg_temp.at(502)), '{}', 'the issuer may take out what is returned');
select is(pg_temp.decided(1, 503, true), 'confirmed', 'accepted');
select is(pg_temp.got(3, op, pg_temp.at(503, more)), 'DKG11 {"field": "id", "reason": "posted"}', 'posted time is no longer the member''s: ' || op)
  from (values ('remove', '{}'::jsonb), ('withdraw', '{}'), ('submit', '{"minutes": 30}')) c(op, more);

-- ── a request that is gone, and a decision about an older one ──
do $$ begin
  update public.project_entries set event = pg_temp.u(999) where id = pg_temp.u(508);
  update public.events set status = 'confirmed' where payload ->> 'entry_id' = pg_temp.u(508)::text;
end $$;
select is(pg_temp.stands(508), 'awaiting 120 203 80', 'a decision on another request moves nothing');
select is(pg_temp.got(3, 'withdraw', pg_temp.at(508)), '{}', 'a member gets time back whose request is gone');
select is(pg_temp.stands(508), 'returned 120 203 80', 'and can go on with it');

-- ── seven days, two yeses, a project closed and a member gone ──
do $$ begin
  update public.events set created_at = now() - interval '8 days' where payload ->> 'entry_id' = pg_temp.u(504)::text;
  perform pg_temp.act_as(3);
  perform public.sweep_pending_events(pg_temp.u(101));
end $$;
select is(pg_temp.mine(3, 504), 'returned 120', 'seven days without a decision give it back');
select is(pg_temp.mine(3, 505), 'awaiting 120', 'control: a younger request waits');
do $$ begin
  delete from public.validation_policies where workspace_id = pg_temp.u(101) and event_type = 'project_time';
  insert into public.validation_policies (workspace_id, event_type, required_count, admins_may_validate, owner_required, validator_scope, sequential, eligible_admin_ids)
  values (pg_temp.u(101), 'project_time', 2, true, true, 'admins', true, array[pg_temp.u(206)]);
end $$;
select is(pg_temp.decided(6, 505, true), 'pending', 'two stages: the first yes');
select is(pg_temp.stands(505), 'awaiting 120 203 80', 'is not enough');
select is(pg_temp.decided(1, 505, true), 'confirmed', 'the owner''s is the second');
select is(pg_temp.stands(505), 'posted 120 203 80', 'and it counts');
do $$ begin
  update public.validation_policies set required_count = 1, owner_required = false, sequential = false where workspace_id = pg_temp.u(101) and event_type = 'project_time';
  update public.freelance_projects set closed_on = '2026-03-20' where id = pg_temp.u(401);
end $$;
select is(pg_temp.decided(1, 506, true), 'confirmed', 'a yes counts when the project was closed meanwhile');
select is(pg_temp.stands(506), 'posted 120 203 80', 'the hours stand');
select is(pg_temp.got(3, 'add', pg_temp.hours(520)), 'DKG11 {"field": "project", "reason": "closed"}', 'a closed project takes no new time');
select is(pg_temp.got(3, 'submit', pg_temp.at(504)), 'DKG11 {"field": "project", "reason": "closed"}', 'nor time sent again');
select is(pg_temp.got(3, 'add', pg_temp.hours(503)), '{"replayed": true}', 'what was added before it closed is answered again');
do $$ begin
  update public.freelance_projects set closed_on = null where id = pg_temp.u(401);
  delete from public.project_entries where id = pg_temp.u(301);
end $$;
select is(pg_temp.got(3, 'submit', pg_temp.at(504)), 'DKN01 {"reason": "team"}', 'taken off the team, nothing is sent again');
select is(pg_temp.got(3, 'remove', pg_temp.at(504)), '{}', 'but what is theirs can be taken out');
select is(jsonb_array_length(pg_temp.got(3, 'mine')::jsonb -> 'projects'), 0, 'and the project is not theirs to read');
do $$ begin update public.members set status = 'exited' where id = pg_temp.u(203); end $$;
select is(pg_temp.got(3, 'mine'), 'DKN01 {"reason": "right"}', 'who left reads nothing');
select is(pg_temp.decided(1, 507, true), 'confirmed', 'their hours are still decided');
select is(pg_temp.stands(507), 'posted 120 203 80', 'and count');

-- ── the words of a decline of another kind ──
insert into public.events (id, workspace_id, type, action, actor_member_id, subject_member_id, payload, status) values
  (pg_temp.u(701), pg_temp.u(101), 'expense', 'submitted', pg_temp.u(203), pg_temp.u(203), '{"amount_cents": 500}', 'pending');
do $$ begin perform pg_temp.act_as(1); perform public.decline_event_v1(pg_temp.u(701), 'No receipt'); end $$;
select is((select e.status || ' ' || d.decision || ' ' || d.reason from public.events e join public.event_decisions d on d.event_id = e.id where e.id = pg_temp.u(701)), 'rejected reject No receipt', 'any request can be declined with words');

-- ── who is left to decide ──
create function pg_temp.short(needed int, own boolean default false) returns boolean language sql volatile as $f$
  select public.validation_rule_short(jsonb_populate_record(null::public.validation_policies, jsonb_build_object('workspace_id', pg_temp.u(101), 'event_type', 'project_time',
    'required_count', needed, 'admins_may_validate', true, 'validator_scope', 'admins', 'eligible_admin_ids', '{}'::text, 'owner_may_self_validate', own)))
$f$;
select is(pg_temp.short(n), wants, what) from (values (1, 1, false, 'three may decide, one is asked'), (2, 2, false, 'two are asked: whoever asks, two others are left'),
  (3, 3, true, 'three are asked: of a request of one of them only two are left')) c(o, n, wants, what) order by o;
do $$ begin update public.members set is_admin = false, co_owner = 'none' where id in (pg_temp.u(202), pg_temp.u(206)); end $$;
select is(pg_temp.short(1), false, 'an owner alone decides alone, so one yes is there');
select is(pg_temp.short(2), true, 'two are not');
do $$ begin update public.members set is_admin = true where id = pg_temp.u(206); end $$;
select is(pg_temp.short(2, true), true, 'an owner who may validate their own helps the owner, not the administrator who asks');
select is((select jsonb_path_query_first(public.workspace_readiness(pg_temp.u(101)), '$[*] ? (@.section == "roles_validation").state') #>> '{}'), 'ready', 'one yes: the setup reads as ready');
do $$ begin update public.validation_policies set required_count = 2 where workspace_id = pg_temp.u(101) and event_type = 'project_time'; end $$;
select is((select jsonb_path_query_first(public.workspace_readiness(pg_temp.u(101)), '$[*] ? (@.section == "roles_validation").reason') #>> '{}'), 'too_few_validators',
  'two of two: nobody of them could ask');

select * from finish();
rollback;
