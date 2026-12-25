-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A meeting or a personal message sent again after a lost answer is there once; a change from an older revision is refused;
-- calling off twice is answered; the calendar address counts only what is sure; a name is looked for as typed. Rolled back.
begin;
select plan(45);

create function pg_temp.u(n int) returns uuid language sql immutable as $$ select ('00000000-0000-4000-8000-00001351' || lpad(n::text, 4, '0'))::uuid $$;
create function pg_temp.act(n int) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true) $$;
create function pg_temp.said(p_sql text) returns text language plpgsql as $$
declare v_detail text;
begin execute p_sql; return 'done';
exception when others then get stacked diagnostics v_detail = pg_exception_detail; return sqlstate || ' ' || v_detail; end $$;

-- 1 Dana, 2 Milo, 3 Ana (whose name holds a percent sign), all of Kontor Süd
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'once1351-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 3) n;
update public.profiles set first_name = 'Dana', last_name = 'Test' where id = pg_temp.u(1);
update public.profiles set first_name = 'Milo', last_name = 'Test' where id = pg_temp.u(2);
update public.profiles set first_name = 'Ana', last_name = '100%' where id = pg_temp.u(3);
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
values (pg_temp.u(101), 'Kontor Süd', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"services": true, "sessions": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01');
create function pg_temp.save(p_request int, p_meeting uuid, p_revision int, p_title text, p_hour int default 9, p_guests uuid[] default array[pg_temp.u(2)])
returns jsonb language sql as $$
  select public.me_meeting_save_v2(pg_temp.u(p_request), p_meeting, p_revision, p_title, date_trunc('day', now()) + make_interval(days => 2, hours => p_hour),
                                   date_trunc('day', now()) + make_interval(days => 2, hours => p_hour + 1), 'Room 2', '', '', p_guests) $$;
create temp table seen (label text primary key, said jsonb);
grant all on seen to authenticated;
grant execute on all functions in schema pg_temp to authenticated;

-- ── a meeting ──
select pg_temp.act(1); set local role authenticated;
insert into seen values ('first', pg_temp.save(901, null, null, 'Planning')), ('again', pg_temp.save(901, null, null, 'Planning'));
select is((select said from seen where label = 'again'), (select said from seen where label = 'first'), 'the same save again answers the same meeting');
insert into seen values ('corrected', pg_temp.save(901, null, null, 'Planning 2027'));
select is((select said ->> 'id' from seen where label = 'corrected'), (select said ->> 'id' from seen where label = 'first'), 'corrected after the lost answer, it is still that meeting');
select is((select (said ->> 'revision')::int from seen where label = 'corrected'), 2, 'and the correction is a change of it');
select is(public.me_meeting_v1((select (said ->> 'id')::uuid from seen where label = 'first')) ->> 'title', 'Planning 2027', 'the corrected title stands');
select is((public.me_meeting_v1((select (said ->> 'id')::uuid from seen where label = 'first')) ->> 'revision')::int, 2, 'the meeting says its revision');
select is(pg_temp.said(format($q$select pg_temp.save(902, %L, 1, 'Old copy')$q$, (select said ->> 'id' from seen where label = 'first'))),
          'DK409 {"reason" : "changed_meanwhile", "revision" : 2}', 'a change made from an older revision is refused');
select is((pg_temp.save(903, (select (said ->> 'id')::uuid from seen where label = 'first'), 2, 'Planning 2027', 10) ->> 'revision')::int, 3, 'a change from the current one is taken');
select is((pg_temp.save(903, (select (said ->> 'id')::uuid from seen where label = 'first'), 2, 'Planning 2027', 10) ->> 'revision')::int, 3, 'and sent again it changes nothing');
select is((pg_temp.save(903, (select (said ->> 'id')::uuid from seen where label = 'first'), 2, 'Planning 2028', 10) ->> 'revision')::int, 4, 'a text corrected after that lost answer is a change of its own save');
select is(pg_temp.said($q$select pg_temp.save(901, null, null, 'Planning 2027')$q$), 'DK409 {"reason" : "changed_meanwhile", "revision" : 4}',
          'the first form, sent again after another device changed the meeting, is told so');
select pg_temp.act(2); select public.block_account(pg_temp.u(1)); select pg_temp.act(1);
insert into seen values ('left out', pg_temp.save(904, (select (said ->> 'id')::uuid from seen where label = 'first'), 4, 'Planning 2028', 11)),
                        ('left out again', pg_temp.save(904, (select (said ->> 'id')::uuid from seen where label = 'first'), 4, 'Planning 2028', 11));
select is((select said -> 'dropped' from seen where label = 'left out'), jsonb_build_array(pg_temp.u(2)), 'a guest who takes no invitation any more is left out, and named');
select is((select said from seen where label = 'left out again'), (select said from seen where label = 'left out'), 'the same save again names them again');
select is(pg_temp.save(904, (select (said ->> 'id')::uuid from seen where label = 'first'), 4, 'Planning 2029', 11),
          (select jsonb_set(said, '{revision}', '6') from seen where label = 'left out'), 'and a text corrected after that is taken');
select pg_temp.act(2); select public.unblock_account(pg_temp.u(1)); select pg_temp.act(1);
select is(pg_temp.said($q$select public.me_meeting_save_v2(null, null, null, 'x', now() + interval '1 day', now() + interval '2 days', '', '', '', '{}')$q$), 'DKN02 request_id', 'a save names its request');
select isnt((public.me_meeting_save_v1(null, 'Older app', now() + interval '3 days', now() + interval '3 days 1 hour', '', '', '', '{}') ->> 'id'), null, 'the released save still works');
select is(pg_temp.said(format($q$select public.me_meeting_save_v1(%L, 'Older app', now() + interval '4 days', now() + interval '4 days 1 hour', '', '', '', '{}')$q$,
          (select said ->> 'id' from seen where label = 'first'))), 'done', 'and changes a meeting without naming its revision');
reset role;
select is((select count(*)::int from public.me_meetings where organiser = pg_temp.u(1)), 2, 'two meetings stand, not five');
select is((select count(*)::int from public.me_meeting_guests g join public.me_meetings m on m.id = g.meeting_id where m.organiser = pg_temp.u(1)), 0, 'the guests are those of the last save');
select pg_temp.act(1); set local role authenticated;
select is(public.me_meeting_cancel_v1((select (said ->> 'id')::uuid from seen where label = 'first')), public.me_meeting_cancel_v1((select (said ->> 'id')::uuid from seen where label = 'first')), 'calling off twice is answered twice');
select pg_temp.act(2);
select is(pg_temp.said(format('select public.me_meeting_cancel_v1(%L)', (select said ->> 'id' from seen where label = 'first'))), 'DKN04 meeting_not_found', 'nobody calls off a meeting of somebody else');
select is(jsonb_array_length(public.me_meeting_invitable_v1('%')), 1, 'a percent sign finds the name that holds one');
select is(jsonb_array_length(public.me_meeting_invitable_v1('_')), 0, 'an underscore finds nobody here');
select is(jsonb_array_length(public.me_meeting_invitable_v1('DAN')), 1, 'large and small letters are the same');

-- ── a personal message, and one to a group ──
select pg_temp.act(1);
insert into seen values ('m1', public.send_account_message_v2(pg_temp.u(2), 'See you at nine', pg_temp.u(1), pg_temp.u(911))), ('m2', public.send_account_message_v2(pg_temp.u(2), 'See you at nine', pg_temp.u(1), pg_temp.u(911))),
                        ('m3', public.send_account_message_v2(pg_temp.u(2), 'See you at nine', pg_temp.u(1), pg_temp.u(912)));
select is((select said from seen where label = 'm2'), (select said from seen where label = 'm1'), 'the same message again answers the same message');
select isnt((select said ->> 'message_id' from seen where label = 'm3'), (select said ->> 'message_id' from seen where label = 'm1'), 'the same words with another request are another message');
select is(pg_temp.said('select public.send_account_message_v2(pg_temp.u(3), ''Hello'', pg_temp.u(1), pg_temp.u(911))'), 'DKG07 ', 'a request used for one person is refused for another');
select is(pg_temp.said('select public.send_account_message_v2(pg_temp.u(2), ''See you at ten'', pg_temp.u(1), pg_temp.u(911))'), 'DKG07 ', 'nor is another text answered as if it had been sent');
select is(pg_temp.said('select public.send_account_message_v2(pg_temp.u(2), ''Hello'', pg_temp.u(2), pg_temp.u(913))'), 'DKN01 account_changed', 'a send of another account is refused');
select isnt(public.send_account_message(pg_temp.u(2), 'Older app', pg_temp.u(1)), null, 'the released send still works');
insert into seen values ('g', jsonb_build_object('id', public.create_account_group('Lunch', array[pg_temp.u(2)], pg_temp.u(1))));
insert into seen select 'g1', public.send_account_group_message_v2((said ->> 'id')::uuid, 'Soup today', pg_temp.u(1), pg_temp.u(921)) from seen where label = 'g';
insert into seen select 'g2', public.send_account_group_message_v2((said ->> 'id')::uuid, 'Soup today', pg_temp.u(1), pg_temp.u(921)) from seen where label = 'g';
select is((select said from seen where label = 'g2'), (select said from seen where label = 'g1'), 'a group message sent again is one message');
select is(pg_temp.said(format('select public.send_account_group_message_v2(%L, ''Bread today'', pg_temp.u(1), pg_temp.u(921))', (select said ->> 'id' from seen where label = 'g'))), 'DKG07 ', 'and not for another text');
select pg_temp.act(3);
select is(pg_temp.said(format('select public.send_account_group_message_v2(%L, ''Hi'', pg_temp.u(3), pg_temp.u(922))', (select said ->> 'id' from seen where label = 'g'))), 'DKN01 conversation', 'only a member of the group writes to it');
reset role;
select is((select count(*)::int from public.account_messages where author_id = pg_temp.u(1)), 3, 'three personal messages stand');

-- ── the calendar address ──
select pg_temp.act(2); set local role authenticated;
create temp table addr as select public.me_calendar_feed_rotate_v1(null, 'Busy') ->> 'token' as token;
reset role;
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values (pg_temp.u(301), pg_temp.u(101), 'Yoga', 1500, 60, 'class', 12, 'online');
insert into public.session_practitioners (id, workspace_id, display_name) values (pg_temp.u(501), pg_temp.u(101), 'Ana');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301));
insert into public.sessions (id, workspace_id, service_id, practitioner_id, starts_at, ends_at, capacity, origin, state)
select pg_temp.u(600 + n), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), date_trunc('day', now()) + make_interval(days => n, hours => 9), date_trunc('day', now()) + make_interval(days => n, hours => 10), 8, 'single', 'scheduled' from generate_series(1, 3) n;
insert into public.session_bookings (workspace_id, session_id, member_id, state, waiting_position) values
  (pg_temp.u(101), pg_temp.u(601), pg_temp.u(202), 'booked', null), (pg_temp.u(101), pg_temp.u(602), pg_temp.u(202), 'waiting', 1);
create function pg_temp.dates() returns int language sql security definer as $$ select jsonb_array_length(public.me_calendar_feed_read_v1((select token from addr)) -> 'items') $$;
select is(pg_temp.dates(), 1, 'busy: the booked class takes time, the waiting place does not');
select pg_temp.act(2); set local role authenticated; select is(public.me_calendar_feed_set_v1('full') ->> 'detail', 'full', 'the full dates are asked for'); reset role;
select is(pg_temp.dates(), 1, 'full: what is not sure stays out too');
insert into public.me_meetings (organiser, title, starts_at, ends_at)
select pg_temp.u(2), 'Short', t, t + interval '1 minute'
  from generate_series(date_trunc('day', now()) + interval '5 days', date_trunc('day', now()) + interval '5 days' + interval '2 minutes' * 2199, interval '2 minutes') t;
select is(pg_temp.dates(), 2201, 'the address does not stop at two thousand dates');

-- ── the book of a project: everybody's work stands in it, and only one's own takes time ──
update public.workspaces set feature_flags = feature_flags || '{"standaloneInvoicing": true}', role_permissions = role_permissions || '{"member": ["issueInvoices", "managePurchases"]}' where id = pg_temp.u(101);
insert into public.freelance_projects (id, workspace_id, customer, title, category, starts, ends) values (pg_temp.u(802), pg_temp.u(101), pg_temp.u(201), 'New website', 'Web', public.workspace_today(pg_temp.u(101)), public.workspace_today(pg_temp.u(101)) + 40);
create function pg_temp.work(p_id int, p_by int, p_kind text, p_hour int, p_supplier uuid default null) returns void language sql as $$
  select pg_temp.act(p_by);
  insert into public.project_entries (id, workspace_id, project, kind, label, supplier, worker, day, at_time, minutes, sell, cost)
  select pg_temp.u(p_id), pg_temp.u(101), pg_temp.u(802), p_kind, 'Work ' || p_id, p_supplier, case when p_kind in ('Time', 'Event') and p_supplier is null then pg_temp.u(200 + p_by) end, (t at time zone 'Europe/Paris')::date, t, 60, case when p_kind in ('Time', 'Sale') then 80 end, case when p_supplier is not null then 50 end
    from (select date_trunc('day', now()) + make_interval(days => 20, hours => p_hour)) x(t) $$;
select pg_temp.work(811, 2, 'Time', 8), pg_temp.work(812, 2, 'Event', 10), pg_temp.work(813, 1, 'Time', 12), pg_temp.work(814, 2, 'Time', 14, pg_temp.u(801)), pg_temp.work(815, 2, 'Sale', 16);
select is((select count(*)::int from jsonb_array_elements(public.me_calendar_page(pg_temp.u(2), date_trunc('day', now()) + interval '20 days', date_trunc('day', now()) + interval '21 days', null, null, 500) -> 'items') i where i ->> 'kind' = 'project'),
          5, 'the calendar shows Milo every entry of the project');
select pg_temp.act(2); set local role authenticated; select is(public.me_calendar_feed_set_v1('busy') ->> 'detail', 'busy', 'the address says busy again'); reset role;
select is(pg_temp.dates(), 2203, 'busy: the hour and the appointment that name him, not what Dana or the print shop did, and no sale');
select is((select string_agg(k, ' ') from unnest(array['811', '812', '813', '814', '815']) k where public.me_own_work(pg_temp.u(2), 'project:' || pg_temp.u(k::int))) || ' '
          || public.me_own_work(pg_temp.u(2), 'project:' || pg_temp.u(802) || ':first')::text, '811 812 false', 'his own work, and the first day of a project is nobody''s');

-- ── a booking that stands at a business the person left ──
insert into public.reservations (id, workspace_id, member_id, starts_at, ends_at, status, space_label)
values (pg_temp.u(701), pg_temp.u(101), pg_temp.u(203), now() + interval '2 days', now() + interval '2 days 2 hours', 'reserved', 'Desk 4');
select pg_temp.act(3); set local role authenticated;
select lives_ok($q$select public.leave_workspace(pg_temp.u(101))$q$, 'Ana leaves');
reset role; select pg_temp.act(2); set local role authenticated;
select is(pg_temp.said('select public.cancel_reservation(pg_temp.u(701))'), 'DKK29 ', 'Milo does not call off her booking');
select pg_temp.act(3);
select lives_ok($q$select public.cancel_reservation(pg_temp.u(701))$q$, 'Ana calls off what still stands there');
reset role;

select ok(not has_function_privilege('authenticated', 'public.me_meeting_save_core(uuid, uuid, uuid, integer, text, timestamptz, timestamptz, text, text, text, uuid[])', 'execute')
      and not has_function_privilege('authenticated', 'public.account_message_send_core(uuid, uuid, text, uuid)', 'execute')
      and not has_function_privilege('anon', 'public.me_meeting_save_v2(uuid, uuid, integer, text, timestamptz, timestamptz, text, text, text, uuid[])', 'execute'),
          'nobody calls the cores, and an anonymous caller calls nothing');
select * from finish();
rollback;
