-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3639 (studio S10): what a person who booked a session is told. A booking writes one booked notice and queues its
-- reminder in its own transaction, also on replay; the minute's job judges a due notice again just before it sends it:
-- a reminder whose session moved and whose booking was then cancelled is dropped, a reminder the person turned off is
-- dropped, nothing is sent with the feature off. A sent notice is one account entry (once, however often the job runs)
-- and one push delivery; a failed push leaves the entry and the booking as they are. The push answers reconcile into
-- provider_accepted, unknown (a timeout after the request left, silence after an hour: never sent again), a retry
-- (at most three attempts) or failed; reconciling twice changes nothing. Each person reads their own. Rolled back.
begin;
select plan(33);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00003639' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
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
create function pg_temp.book(p_user int, p_req int, p_session int, p_member int) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.book_session_once(%L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.u(p_session), pg_temp.u(p_member)))
$f$;
create function pg_temp.notices(p_member int, p_kind text) returns text language sql as $f$
  select coalesce(string_agg(state || coalesce(':' || dropped_reason, ''), ',' order by created_datetime), 'none')
    from public.session_notices where member_id = pg_temp.u(p_member) and kind = p_kind
$f$;
grant execute on all functions in schema pg_temp to authenticated;

do $setup$
begin
  -- no push configured on this installation, until the scene that configures it
  delete from public.push_config;
end
$setup$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'notices3639-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 6) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Studio Notices', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "sessions": true, "sessionNotices": true}', '{"member": ["makeReservations"]}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '2026-01-01'),
  (pg_temp.u(205), pg_temp.u(101), pg_temp.u(5), false, false, 'active', '2026-01-01');
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 0, 60, 'class', 6, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Studio 1', 'yoga', 12), (pg_temp.u(402), pg_temp.u(101), 'Studio 2', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana'), (pg_temp.u(502), pg_temp.u(101), 'Ben');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301)), (pg_temp.u(101), pg_temp.u(502), pg_temp.u(301));
-- 701: a free class in three days; 702: another in four days; 703: a third in five days (another room and teacher)
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state)
select pg_temp.u(700 + n), pg_temp.u(101), pg_temp.u(301), pg_temp.u(pr), pg_temp.u(room),
       date_trunc('hour', now()) + start_after, date_trunc('hour', now()) + start_after + interval '1 hour',
       6, 'single', 'scheduled'
  from (values (1, 501, 401, interval '3 days'), (2, 501, 401, interval '4 days'),
               (3, 502, 402, interval '5 days')) v(n, pr, room, start_after);

-- ── a booking writes its notices, once ────────────────────────────────────────────────────────────────────────────
select ok(pg_temp.book(2, 9001, 701, 202) like '{%', 'a person books a class');
select is(pg_temp.book(2, 9001, 701, 202) like '%"replayed": true%', true, 'the same request answers again');
select is(pg_temp.notices(202, 'session_booked'), 'queued', 'one booked notice, also on replay');
select is(pg_temp.notices(202, 'session_reminder'), 'queued', 'and one reminder queued');
select ok((select n.due_at = s.starts_at - interval '1440 minutes' and n.revision = s.revision
             from public.session_notices n join public.sessions s on s.id = n.session_id
            where n.member_id = pg_temp.u(202) and n.kind = 'session_reminder'),
  'the reminder is due the lead time before the start and names the session revision');

-- ── the job sends it: an account entry, and a push that cannot be queued leaves it ────────────────────────────────
select lives_ok($$select public.session_notices_dispatch()$$, 'the job runs');
select is(pg_temp.notices(202, 'session_booked'), 'sent', 'the booked notice is sent');
select is(pg_temp.notices(202, 'session_reminder'), 'queued', 'the reminder waits for its time');
select is((select count(*)::int from public.events where type = 'session_booked' and subject_member_id = pg_temp.u(202)), 1,
  'one account entry of its own type');
select is((select string_agg(channel || ':' || state, ',' order by channel) from public.session_notice_deliveries
            where member_id = pg_temp.u(202)), 'feed:delivered,push:failed',
  'the feed delivered; the push failed without a push configuration');
select ok((select detail like '%not configured%' from public.session_notice_attempts a
             join public.session_notice_deliveries d on d.id = a.delivery_id where d.member_id = pg_temp.u(202)),
  'the failed attempt says why');
select is((select state from public.session_bookings where session_id = pg_temp.u(701) and member_id = pg_temp.u(202)), 'booked',
  'a failed push neither undoes nor repeats the booking');
select lives_ok($$select public.session_notices_dispatch()$$, 'the job runs again');
select is((select count(*)::int from public.events where type = 'session_booked' and subject_member_id = pg_temp.u(202)), 1,
  'and adds no second entry');

-- ── booked, queued, moved, cancelled before the reminder's time: the reminder is dropped ──────────────────────────
do $configured$
begin
  insert into public.push_config (id, functions_url, anon_key) values (true, 'https://push-fixture.example.test', 'public-test-key');
end
$configured$;
select ok(pg_temp.book(3, 9002, 702, 203) like '{%', 'another person books the next class');
update public.sessions set starts_at = starts_at + interval '1 hour', ends_at = ends_at + interval '1 hour',
                           revision = revision + 1
 where id = pg_temp.u(702);
select ok(pg_temp.run_as(3, format('select public.cancel_session_booking(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(9003),
            (select id from public.session_bookings where session_id = pg_temp.u(702) and member_id = pg_temp.u(203)))) like '{%',
  'the session moves, then the person cancels');
update public.session_notices set due_at = now() - interval '1 minute' where member_id = pg_temp.u(203);
select lives_ok($$select public.session_notices_dispatch()$$, 'the job runs at the reminder''s time');
select is(pg_temp.notices(203, 'session_reminder'), 'dropped:superseded', 'the obsolete reminder is dropped');
select is((select count(*)::int from public.events where type = 'session_reminder' and subject_member_id = pg_temp.u(203)), 0,
  'and nothing tells the person their class starts');

-- ── a reminder the person turned off is read by the job ────────────────────────────────────────────────────────────
select ok(pg_temp.book(4, 9004, 703, 204) like '{%', 'a third person books');
select is(pg_temp.run_as(4, format('select public.session_notice_choice_set_v1(%L, %L, false)::text', pg_temp.u(101), 'session_reminder'))::jsonb,
  '[{"kind": "session_booked", "enabled": true}, {"kind": "session_reminder", "enabled": false}]'::jsonb,
  'they turn their reminders off');
update public.session_notices set due_at = now() - interval '1 minute' where member_id = pg_temp.u(204);
select lives_ok($$select public.session_notices_dispatch()$$, 'the job runs');
select is(pg_temp.notices(204, 'session_reminder') || '/' || pg_temp.notices(204, 'session_booked'), 'dropped:declined/sent',
  'their reminder is dropped as declined; the booking they did not turn off is told');
select ok((select state = 'queued' and attempts = 1 from public.session_notice_deliveries
            where member_id = pg_temp.u(204) and channel = 'push'),
  'with a push configured, the push is queued as attempt one');

-- ── the push answers ───────────────────────────────────────────────────────────────────────────────────────────────
insert into public.session_notices (id, workspace_id, kind, booking_id, session_id, member_id, occasion, state, decided_at)
select pg_temp.u(800 + k), pg_temp.u(101), 'session_booked', b.id, b.session_id, b.member_id, 'fixture-' || k, 'sent', now()
  from public.session_bookings b, generate_series(1, 5) k
 where b.member_id = pg_temp.u(202) and b.session_id = pg_temp.u(701);
insert into public.session_notice_deliveries (id, workspace_id, notice_id, member_id, kind, channel, state, attempts)
select pg_temp.u(850 + k), pg_temp.u(101), pg_temp.u(800 + k), pg_temp.u(202), 'session_booked', 'push', 'queued', 1
  from generate_series(1, 5) k;
insert into public.session_notice_attempts (workspace_id, delivery_id, attempt, outcome, net_request_id, at)
select pg_temp.u(101), pg_temp.u(850 + k), 1, 'queued', 936390000 + k,
       case when k = 5 then now() - interval '2 hours' else now() end
  from generate_series(1, 5) k;
insert into net._http_response (id, status_code, content, timed_out, created) values
  (936390001, 200, '{"sent":1,"unknown":0,"retryable":0,"devices":1}', false, now()),
  (936390002, null, null, true, now()),
  (936390003, 503, '{"error":"busy"}', false, now()),
  (936390004, 200, '{"sent":0,"unknown":0,"retryable":0,"devices":0}', false, now());
select is(public.session_notice_reconcile(), 5, 'the five answers are reconciled');
select is((select string_agg(state, ',' order by id) from public.session_notice_deliveries
            where id in (pg_temp.u(851), pg_temp.u(852), pg_temp.u(853), pg_temp.u(854), pg_temp.u(855))),
  'provider_accepted,unknown,retry,failed,unknown',
  'reached a device; a timeout after the request left; a retry; no device; silence after an hour');
select is(public.session_notice_reconcile(), 0, 'reconciling again changes nothing');
update public.session_notice_deliveries set next_attempt_at = now() - interval '1 minute' where id = pg_temp.u(853);
select lives_ok($$select public.session_notices_dispatch()$$, 'the job runs after the retry''s time');
select is((select attempts || ':' || state from public.session_notice_deliveries where id = pg_temp.u(853)), '2:queued',
  'the retry is the second attempt, under the same delivery');
select is((select count(*)::int from public.session_notice_attempts where delivery_id = pg_temp.u(852)), 2,
  'the timed-out push is not sent again');

-- ── nothing with the feature off; each person reads their own ──────────────────────────────────────────────────────
update public.workspaces set feature_flags = feature_flags || '{"sessionNotices": false}' where id = pg_temp.u(101);
select ok(pg_temp.book(5, 9005, 701, 205) like '{%', 'with the notices off a person still books');
select is(pg_temp.notices(205, 'session_booked'), 'none', 'and is told nothing');
select is(pg_temp.run_as(3, format('select count(*)::text from public.session_notice_deliveries where member_id = %L', pg_temp.u(202)))
          || '/' || pg_temp.run_as(2, format('select count(*)::text from public.session_notice_deliveries where member_id = %L', pg_temp.u(202)))
          || '/' || pg_temp.run_as(3, format('select count(*)::text from public.events where type = %L and subject_member_id = %L',
                                              'session_booked', pg_temp.u(202))),
  '0/7/0', 'another member reads neither the deliveries nor the entries of a person; the person reads theirs');

select * from finish();
rollback;
