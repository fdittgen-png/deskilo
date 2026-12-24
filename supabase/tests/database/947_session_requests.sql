-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Classes joined on request (1257): a class whose service takes requests books nobody directly but whoever books for
-- anyone; a person sends a request (with a short message, until the requests close), which holds no place; whoever
-- books for anyone accepts it, booking the person with the class's rules judged again, or declines it with a reason;
-- the practitioner decides only where the business lets them, and only for their own sessions; nobody decides their
-- own request, a customer decides nothing, an assistant never decides. A full class refuses the acceptance, or puts
-- the person on the waiting list where the business says so; a course is booked whole or not at all. Every answer is
-- given again for the same request id and read back by session_request_outcome; each decision is audited once and
-- told to the person once. With the feature off every class is booked directly. Rolled back.
begin;
select plan(50);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00009471' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.run_as(n int, p_sql text, p_client text default null) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')
    || case when p_client is null then '{}'::jsonb else jsonb_build_object('client_id', p_client) end)::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
-- a field of an answer, or the refusal's code and reason
create function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k
              when p like 'ERR % {%' then split_part(p, ' ', 2) || ' ' || (substr(p, position('{' in p))::jsonb ->> 'reason')
              else p end
$f$;
create function pg_temp.book(p_user int, p_req int, p_session int, p_member int) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.book_session_once(%L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.u(p_session), pg_temp.u(p_member)))
$f$;
create function pg_temp.send(p_user int, p_req int, p_session int, p_member int, p_message text default null)
returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.session_join_request_send_v1(%L, %L, %L, null, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.u(p_session), pg_temp.u(p_member), p_message))
$f$;
create function pg_temp.send_course(p_user int, p_req int, p_series int, p_member int) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.session_join_request_send_v1(%L, %L, null, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.u(p_series), pg_temp.u(p_member)))
$f$;
-- the open (else the latest) request of [p_member] for session or course [p_of]
create function pg_temp.jr(p_member int, p_of int) returns uuid language sql as $f$
  select id from public.session_join_requests
   where member_id = pg_temp.u(p_member) and pg_temp.u(p_of) in (session_id, course_series_id)
   order by state = 'requested' desc, created_datetime desc, id limit 1
$f$;
create function pg_temp.decide(p_user int, p_req int, p_jr uuid, p_accept boolean, p_reason text default null,
                               p_client text default null) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.session_join_request_decide_v1(%L, %L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), p_jr, p_accept, p_reason), p_client)
$f$;
create function pg_temp.state_of(p_session int, p_member int) returns text language sql as $f$
  select string_agg(state || coalesce(':' || waiting_position, ''), ',' order by created_datetime)
    from public.session_bookings where session_id = pg_temp.u(p_session) and member_id = pg_temp.u(p_member)
$f$;
create function pg_temp.setting(p_key text, p_value jsonb) returns void language sql as $f$
  update public.setting_values set valid_to = now() - interval '1 second'
   where scope = 'workspace' and workspace_id = pg_temp.u(101) and key = p_key and valid_to is null;
  insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), p_key, p_value);
$f$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'join9471-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 7) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Studio Requests', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'prod',
   '{"services": true, "sessions": true, "sessionNotices": true, "sessionRequests": true}', '{"member": ["makeReservations", "accessProd"]}');
-- 201 the owner (books for anyone); 202 Bea, 203 Carl, 204 Dina book for themselves; 206 Ana and 207 Ben teach
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n = 1, 'active', '2026-01-01'
  from unnest(array[1, 2, 3, 4, 6, 7]) n;
-- Yoga takes requests; Pilates follows the business, which books directly
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery,
                             session_join) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 0, 60, 'class', 6, 'on_site', 'request'),
  (pg_temp.u(302), pg_temp.u(101), 'Pilates', 0, 60, 'class', 6, 'on_site', null);
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Studio 1', 'yoga', 12), (pg_temp.u(402), pg_temp.u(101), 'Studio 2', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana', pg_temp.u(206)), (pg_temp.u(502), pg_temp.u(101), 'Ben', pg_temp.u(207));
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
select pg_temp.u(101), pg_temp.u(p), pg_temp.u(s) from unnest(array[501, 502]) p, unnest(array[301, 302]) s;
-- 711: Ana's Yoga of one place in three days; 712: Ben's Yoga later that day; 713: Pilates; 714: Yoga in ten hours,
-- inside the 24 hours the requests close before; 715: Ana's Yoga in four days; 716: Ben's Yoga in five days
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state)
select pg_temp.u(700 + n), pg_temp.u(101), pg_temp.u(svc), pg_temp.u(pr), pg_temp.u(room),
       date_trunc('hour', now()) + start_after, date_trunc('hour', now()) + start_after + interval '1 hour',
       cap, 'single', 'scheduled'
  from (values (11, 301, 501, 401, interval '3 days', 1), (12, 301, 502, 402, interval '3 days 2 hours', 6),
               (13, 302, 501, 402, interval '3 days 4 hours', 6), (14, 301, 501, 401, interval '10 hours', 6),
               (15, 301, 501, 401, interval '4 days', 6), (16, 301, 502, 402, interval '5 days', 6))
       v(n, svc, pr, room, start_after, cap);
-- a Yoga course of two occurrences taught by Ana, the second of one place
insert into public.session_course_series (id, workspace_id, service_id, title, occurrences)
values (pg_temp.u(801), pg_temp.u(101), pg_temp.u(301), 'Yoga for beginners', 2);
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, course_series_id, starts_at, ends_at, capacity,
                             origin, state)
select pg_temp.u(720 + n), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.u(401), pg_temp.u(801),
       date_trunc('hour', now()) + make_interval(days => 7 + n), date_trunc('hour', now()) + make_interval(days => 7 + n, hours => 1),
       case when n = 2 then 1 else 5 end, 'single', 'scheduled'
  from generate_series(1, 2) n;

-- ── the way to join ───────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.book(2, 9001, 711, 202), 'x'), 'DKO08 request_needed',
  'a class that takes requests is not booked directly by the person');
select is(pg_temp.f(pg_temp.send(2, 9002, 713, 202), 'x'), 'DKO08 request_direct',
  'a class booked directly takes no request');
select ok(pg_temp.book(1, 9003, 712, 204) like '{%', 'whoever books for anyone books a person into it directly');

-- ── sending ───────────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.send(2, 9004, 711, 202, 'First time, a bad knee'), 'state'), 'requested', 'Bea asks to join');
select is((select count(*)::int from public.session_bookings where session_id = pg_temp.u(711)), 0,
  'a request holds no place while it waits');
select is(pg_temp.f(pg_temp.send(2, 9004, 711, 202, 'First time, a bad knee'), 'replayed'), 'true',
  'the same request answers again');
select is(pg_temp.f(pg_temp.send(2, 9004, 711, 202, 'Another text'), 'x'), 'ERR DKO10',
  'the same request id with another message is refused');
select is(pg_temp.f(pg_temp.send(2, 9005, 711, 202), 'x'), 'DKO08 request_waiting', 'a second request waits for nobody');
select is(pg_temp.f(pg_temp.send(3, 9006, 711, 203, repeat('x', 281)), 'x'), 'DKO08 message_too_long',
  'a message longer than the business allows is refused');
select is(pg_temp.run_as(3, format('select public.session_join_request_send_v1(%L, %L, %L, null, %L, %L)::text',
            pg_temp.u(101), pg_temp.u(9007), pg_temp.u(714), pg_temp.u(203), null)),
  'ERR DKO08 {"hours": 24, "reason": "requests_closed"}', 'requests are closed 24 hours before the start, and it says so');
select is(pg_temp.f(pg_temp.send(3, 9008, 711, 202), 'x'), 'DKO08 not_allowed', 'nobody sends a request for another customer');
select is(pg_temp.f(pg_temp.send(2, 9009, 712, 204), 'x'), 'DKO08 not_allowed', 'nor Bea for Dina');
select is(pg_temp.f(pg_temp.send(4, 9010, 712, 204), 'x'), 'DKO08 already_booked', 'a person with a place sends no request');

-- ── who decides ───────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.decide(3, 9020, pg_temp.jr(202, 711), true), 'x'), 'DKO08 not_allowed', 'a customer decides nothing');
select is(pg_temp.f(pg_temp.decide(6, 9021, pg_temp.jr(202, 711), true), 'x'), 'DKO08 not_allowed',
  'the practitioner does not decide while the business keeps it to the staff');
select is(pg_temp.f(pg_temp.decide(1, 9022, pg_temp.jr(202, 711), true, null, 'assistant-1'), 'x'), 'DKO08 not_allowed',
  'an assistant never decides, even for the owner');
select is(pg_temp.f(pg_temp.send(1, 9023, 716, 201), 'state'), 'requested', 'the owner asks to join a class himself');
select is(pg_temp.f(pg_temp.decide(1, 9024, pg_temp.jr(201, 716), true), 'x'), 'DKO08 own_request', 'and does not decide it');

-- ── accepted ──────────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.decide(1, 9025, pg_temp.jr(202, 711), true), 'outcome'), 'booked', 'the owner accepts: Bea is booked');
select is(pg_temp.state_of(711, 202), 'booked', 'she holds the place, once');
select is(pg_temp.f(pg_temp.decide(1, 9025, pg_temp.jr(202, 711), true), 'replayed'), 'true', 'the same decision answers again');
select is(pg_temp.run_as(1, format('select public.session_request_outcome(%L, %L) ->> %L', pg_temp.u(101), pg_temp.u(9025), 'outcome'))
          || '/' || pg_temp.run_as(3, format('select public.session_request_outcome(%L, %L)::text', pg_temp.u(101), pg_temp.u(9025))),
  'booked/null', 'the decider reads its answer back; nobody else does');
select is(pg_temp.f(pg_temp.decide(1, 9026, pg_temp.jr(202, 711), false), 'x'), 'DKO08 request_decided',
  'an answered request is not answered again');
select is((select e.status || ':' || e.action || ':' || d.decision || ':' || d.member_id::text || ':' || d.decided_by_system
             from public.events e join public.event_decisions d on d.event_id = e.id
            where e.type = 'session_join_request' and e.subject_member_id = pg_temp.u(202)),
  'confirmed:approved:accept:' || pg_temp.u(201) || ':false', 'the decision is audited once: who accepted, when');
select is((select string_agg(kind, ',' order by kind) from public.session_notices
            where member_id = pg_temp.u(202) and kind in ('session_booked', 'session_request_accepted')),
  'session_booked,session_request_accepted', 'Bea''s notices are queued');
select lives_ok($$select public.session_notices_dispatch()$$, 'the notices are sent');
select is((select string_agg(kind || ':' || state || coalesce(':' || dropped_reason, ''), ',' order by kind)
             from public.session_notices
            where member_id = pg_temp.u(202) and kind in ('session_booked', 'session_request_accepted')),
  'session_booked:dropped:superseded,session_request_accepted:sent',
  'she is told once, that her request was accepted, not also that she booked');
select is(pg_temp.run_as(2, format('select string_agg(type || %L || coalesce(payload #>> %L, %L), %L) from public.events where subject_member_id = %L and type = %L',
            ':', '{request,outcome}', '-', ',', pg_temp.u(202), 'session_request_accepted')),
  'session_request_accepted:booked', 'her account entry says what the acceptance gave');

-- ── a full class ──────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.send(3, 9030, 711, 203), 'state'), 'requested', 'Carl asks to join the class that is now full');
select is(pg_temp.f(pg_temp.decide(1, 9031, pg_temp.jr(203, 711), true), 'x'), 'DKO08 request_full',
  'its acceptance is refused while the business refuses when full');
select is((select state from public.session_join_requests where id = pg_temp.jr(203, 711)), 'requested',
  'and the request keeps waiting');
select pg_temp.setting('sessions.request_when_full', '"waiting"');
select is(pg_temp.f(pg_temp.decide(1, 9032, pg_temp.jr(203, 711), true), 'outcome'), 'waiting',
  'where the business puts people on the waiting list, accepting puts him there');
select is(pg_temp.state_of(711, 203), 'waiting:1', 'first in line');

-- ── declined ──────────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.send(4, 9040, 715, 204, 'Can I come?'), 'state'), 'requested', 'Dina asks to join Ana''s class');
select is(pg_temp.f(pg_temp.decide(1, 9041, pg_temp.jr(204, 715), false, 'Advanced level only'), 'state'), 'declined',
  'the owner declines, saying why');
select is((select coalesce(booking_id::text, 'no place') || ':' || (facts ->> 'reason') from public.session_notices
            where member_id = pg_temp.u(204) and kind = 'session_request_declined'),
  'no place:Advanced level only', 'she is told, with the reason, and holds nothing');

-- ── the practitioner decides their own sessions where the business lets them ──────────────────────────────────────
select pg_temp.setting('sessions.request_deciders', '"staff_and_practitioner"');
select is(pg_temp.f(pg_temp.send(4, 9050, 715, 204), 'state') || '/' || pg_temp.f(pg_temp.send(4, 9051, 716, 204), 'state'),
  'requested/requested', 'Dina asks again, and for Ben''s class');
select is(pg_temp.f(pg_temp.decide(6, 9052, pg_temp.jr(204, 715), true), 'outcome'), 'booked', 'Ana accepts for her own class');
select is(pg_temp.f(pg_temp.decide(6, 9053, pg_temp.jr(204, 716), true), 'x'), 'DKO08 not_allowed', 'but not for Ben''s');
select is(pg_temp.run_as(6, format('select jsonb_array_length(public.session_join_requests_v1(%L))::text', pg_temp.u(101)))
          || '/' || pg_temp.run_as(7, format('select jsonb_array_length(public.session_join_requests_v1(%L))::text', pg_temp.u(101))),
  '0/2', 'each reads only the requests they decide (Ben: Dina''s and the owner''s)');

-- ── a course, whole or not at all ─────────────────────────────────────────────────────────────────────────────────
select ok(pg_temp.book(1, 9060, 722, 203) like '{%', 'the staff fill the course''s last occurrence');
select is(pg_temp.f(pg_temp.send_course(2, 9061, 801, 202), 'state'), 'requested', 'Bea asks to join the course');
select is(pg_temp.f(pg_temp.decide(1, 9062, pg_temp.jr(202, 801), true), 'x'), 'DKO08 request_full',
  'accepting is refused: one occurrence is full');
select is((select count(*)::int from public.session_bookings where member_id = pg_temp.u(202)
                                                              and session_id in (pg_temp.u(721), pg_temp.u(722)))
          + (select count(*)::int from public.session_enrolments where member_id = pg_temp.u(202)), 0,
  'and she holds none of its occurrences, nor an enrolment');

-- ── a person's data export reads their requests; with the feature off every class is booked directly ──────────────
select is(pg_temp.run_as(4, format('select (select count(*) from jsonb_array_elements(public.export_my_data(%L) -> %L))::text',
            pg_temp.u(101), 'session_join_requests')), '3', 'Dina exports her three requests');
update public.workspaces set feature_flags = feature_flags || '{"sessionRequests": false}' where id = pg_temp.u(101);
select is(pg_temp.f(pg_temp.send(3, 9070, 712, 203), 'x'), 'ERR DKN01', 'with the feature off no request is sent');
select ok(pg_temp.book(3, 9071, 712, 203) like '{%', 'and the class is booked directly');

-- ── on the test side the owner answers their own ──────────────────────────────────────────────────────────────────
update public.workspaces set environment = 'dev', feature_flags = feature_flags || '{"sessions": true, "sessionRequests": true}' where id = pg_temp.u(101);
select is(pg_temp.f(pg_temp.decide(1, 9098, pg_temp.jr(201, 716), true), 'x'), 'DKO08 own_request',
  'a business that was live keeps asking its second person after the switch to test');
-- the business of this file is a live one: without the day it went live it is a side that only ever was a test side
alter table public.workspaces disable trigger workspaces_keep_live_since;
update public.workspaces set live_since = null where id = pg_temp.u(101);
alter table public.workspaces enable trigger workspaces_keep_live_since;
select is(pg_temp.f(pg_temp.decide(1, 9099, pg_temp.jr(201, 716), true), 'state'), 'accepted',
  'the owner accepts their own request where the business only ever practised');
select is((select e.payload ->> 'what' || ' ' || (e.payload ->> 'test_side') from public.events e
            where e.workspace_id = pg_temp.u(101) and e.type = 'sole_decision'), 'request_accepted true',
  'and the history says that it was decided alone on the test side');

select * from finish();
rollback;
