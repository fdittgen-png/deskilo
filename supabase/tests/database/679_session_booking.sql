-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3632 (studio S3): booking a place in a session and cancelling it. The last place goes to one person, the next one
-- waits (waiting consumes nothing); the same person is not in two sessions at once; a request answers once, and another
-- payload under its id is refused; a priced session is paid for by what the person holds in the same transaction, or
-- refused with nothing booked; a person books for themselves, staff for anyone (an accountless customer too), nobody
-- else; booking opens and closes on the rule; a booking keeps the rule and the deadline it was made under; in time what
-- paid comes back, late the rule decides; a freed place goes to the first person waiting. Rolled back.
begin;
select plan(51);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00003632' || lpad(n::text, 4, '0'))::uuid;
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
create function pg_temp.cancel(p_user int, p_req int, p_booking uuid) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.cancel_session_booking(%L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), p_booking))
$f$;
create function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k else p end
$f$;
create function pg_temp.state_of(p_session int, p_member int) returns text language sql as $f$
  select string_agg(state || coalesce(':' || waiting_position, ''), ',' order by created_datetime)
    from public.session_bookings where session_id = pg_temp.u(p_session) and member_id = pg_temp.u(p_member)
$f$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'studio3632-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 6) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Studio Booking', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "sessions": true, "sessionPasses": true, "invoiceCreditNotes": true, "standaloneInvoicing": true}', '{"member": ["makeReservations"]}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '2026-01-01'),
  -- a local customer with no account, booked by the staff
  (pg_temp.u(206), pg_temp.u(101), null, false, false, 'active', '2026-01-01');
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 0, 60, 'class', 1, 'on_site'),
  (pg_temp.u(302), pg_temp.u(101), 'Pilates', 1500, 60, 'class', 4, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Studio 1', 'yoga', 12), (pg_temp.u(402), pg_temp.u(101), 'Studio 2', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana'), (pg_temp.u(502), pg_temp.u(101), 'Ben');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301)), (pg_temp.u(101), pg_temp.u(502), pg_temp.u(302)),
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(302));
-- 701: a free class of one place in three days; 702: a priced class at the same hour (another room and teacher);
-- 703: a priced class the day after; 704: a class in thirty days (not open); 705: a priced class in two hours
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state,
                             offered_price_minor, currency)
select pg_temp.u(700 + n), pg_temp.u(101), pg_temp.u(svc), pg_temp.u(pr), pg_temp.u(room),
       date_trunc('hour', now()) + start_after, date_trunc('hour', now()) + start_after + interval '1 hour',
       cap, 'single', 'scheduled', price, case when price is null then null else 'EUR' end
  from (values (1, 301, 501, 401, interval '3 days', 1, null::bigint),
               (2, 302, 502, 402, interval '3 days', 4, 1500::bigint),
               (3, 302, 502, 402, interval '4 days', 4, 1500::bigint),
               (4, 301, 501, 401, interval '30 days', 1, null::bigint),
               (5, 302, 502, 402, interval '2 hours', 4, 1500::bigint)) v(n, svc, pr, room, start_after, cap, price);
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, quota_period, quota, validity_days,
                                                 category_ids, price_minor, currency) values
  (pg_temp.u(901), pg_temp.u(101), 'session_pass', 'Ten classes', 10, null, null, 180, '{}', 12000, 'EUR');
insert into public.session_entitlements (id, workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                         state, source_kind, granted_by_member_id, grant_reason)
select pg_temp.u(950), pg_temp.u(101), pg_temp.u(202), pg_temp.u(901),
       jsonb_build_object('kind', p.kind, 'name', p.name, 'sessions', p.sessions, 'validity_days', p.validity_days,
                          'category_ids', to_jsonb(p.category_ids)),
       10, public.workspace_today(pg_temp.u(101)) - 1, public.workspace_today(pg_temp.u(101)) + 179, 'active', 'grant', pg_temp.u(201), 'welcome'
  from public.session_entitlement_products p where p.id = pg_temp.u(901);

-- ── the last place ──
select set_config('t.b1', pg_temp.book(2, 1001, 701, 202), false);
select is(pg_temp.f(current_setting('t.b1'), 'state'), 'booked', 'the last place of a free class is booked');
select is(pg_temp.f(current_setting('t.b1'), 'cancel_deadline')::timestamptz,
          (select starts_at - interval '12 hours' from public.sessions where id = pg_temp.u(701)),
          'the booking keeps its cancellation deadline: twelve hours before, the business default');
select is(pg_temp.f(pg_temp.book(2, 1001, 701, 202), 'replayed'), 'true', 'the same request answers the same booking');
select is(pg_temp.f(pg_temp.book(2, 1001, 701, 202), 'booking_id'), pg_temp.f(current_setting('t.b1'), 'booking_id'), 'and names it');
select is(pg_temp.book(2, 1001, 703, 202), 'ERR DKO10', 'the same request id with another session is refused');
select is(pg_temp.f(pg_temp.book(3, 1002, 701, 203), 'state'), 'waiting', 'the next person waits');
select is(pg_temp.state_of(701, 204), null, 'nobody else holds a place yet');
select is(pg_temp.f(pg_temp.book(4, 1003, 701, 204), 'waiting_position'), '2', 'and the one after waits second');
select is((select count(*)::int from public.session_bookings where session_id = pg_temp.u(701) and state = 'booked'), 1,
          'one place, one booking');

-- ── one person, one place at a time ──
select is(pg_temp.book(2, 1004, 702, 202), 'ERR DKO08 {"reason": "clash"}', 'a person is not booked in two sessions at the same hour');

-- ── what pays ──
select is(pg_temp.book(3, 1005, 703, 203), 'ERR DKO03 {"reason": "nothing_to_take", "period_date": "' ||
          ((date_trunc('hour', now()) + interval '4 days') at time zone 'Europe/Paris')::date || '"}',
          'a priced class with nothing to pay for it is refused');
select is(pg_temp.state_of(703, 203), null, 'and nothing is booked');
select set_config('t.b2', pg_temp.book(2, 1006, 703, 202), false);
select is(pg_temp.f(current_setting('t.b2'), 'state'), 'booked', 'a priced class is booked with the pass the person holds');
select is((select sessions_left from public.session_entitlements where id = pg_temp.u(950)), 9, 'and the pass gives one session');

-- ── who may book for whom ──
select is(pg_temp.book(3, 1007, 703, 204), 'ERR DKO08 {"reason": "not_allowed"}', 'a member books for themselves only');
select is(pg_temp.f(pg_temp.book(1, 1008, 701, 206), 'state'), 'waiting', 'the staff book for a customer with no account');
select is(pg_temp.book(6, 1009, 701, 206), 'ERR DKO08 {"reason": "not_allowed"}', 'someone of no business books nothing');

-- ── the window ──
select matches(pg_temp.book(2, 1010, 704, 202), '^ERR DKO08 .*"not_open"', 'a class in thirty days is not open yet (fourteen days)');

-- ── cancelling in time: what paid comes back, the first person waiting takes the place ──
select set_config('t.c1', pg_temp.cancel(2, 1011, pg_temp.f(current_setting('t.b1'), 'booking_id')::uuid), false);
select is(pg_temp.f(current_setting('t.c1'), 'late'), 'false', 'cancelled three days ahead is in time');
select is(pg_temp.state_of(701, 203), 'booked', 'the first person waiting takes the place');
select is(pg_temp.state_of(701, 204), 'waiting:2', 'the second keeps waiting');
select is(pg_temp.f(pg_temp.cancel(2, 1012, pg_temp.f(current_setting('t.b1'), 'booking_id')::uuid), 'state'), 'cancelled',
          'a booking cancelled again under another request answers cancelled');
select is((select count(*)::int from public.session_bookings where session_id = pg_temp.u(701) and state = 'booked'), 1,
          'and frees no second place');

-- ── a booking keeps the rule it was made under ──
insert into public.setting_values (scope, workspace_id, key, value)
values ('workspace', pg_temp.u(101), 'sessions.cancel_deadline_hours', '24'::jsonb);
select set_config('t.b4', pg_temp.book(2, 1013, 702, 202), false);
select is(pg_temp.f(current_setting('t.b4'), 'rule_version'), '2', 'a changed rule makes a new version');
select is((select cancel_deadline from public.session_bookings where id = pg_temp.f(current_setting('t.b2'), 'booking_id')::uuid),
          (select starts_at - interval '12 hours' from public.sessions where id = pg_temp.u(703)),
          'a booking made before keeps its twelve hours');

-- ── cancelling late: under the default rule the session stays spent ──
select set_config('t.b5', pg_temp.book(2, 1014, 705, 202), false);
select is(pg_temp.f(pg_temp.cancel(2, 1015, pg_temp.f(current_setting('t.b5'), 'booking_id')::uuid), 'late'), 'true',
          'cancelled two hours ahead of a twenty-four-hour deadline is late');
select is((select sessions_left from public.session_entitlements where id = pg_temp.u(950)), 7,
          'and the session it used stays spent (three booked: 703, 702, 705)');

-- ── a freed place with nothing to pay for it is held, never sold ──
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state,
                             offered_price_minor, currency)
select pg_temp.u(700 + n), pg_temp.u(101), pg_temp.u(302), pg_temp.u(502), pg_temp.u(402),
       date_trunc('hour', now()) + start_after, date_trunc('hour', now()) + start_after + interval '1 hour', 1, 'single', 'scheduled',
       1500, 'EUR'
  from (values (6, interval '5 days'), (7, interval '6 days')) v(n, start_after);
select set_config('t.b6', pg_temp.book(2, 1020, 706, 202), false);
select is(pg_temp.f(pg_temp.book(3, 1021, 706, 203), 'state'), 'waiting', 'a person with no pass waits for a priced class');
select pg_temp.cancel(2, 1022, pg_temp.f(current_setting('t.b6'), 'booking_id')::uuid);
select is(pg_temp.state_of(706, 203), 'offered', 'the freed place is held for them: they hold nothing that pays for it');
select is((select count(*)::int from public.session_notices where member_id = pg_temp.u(203) and kind = 'session_place_offered'), 1,
          'and they are told once');
insert into public.session_entitlements (id, workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                         state, source_kind, granted_by_member_id, grant_reason)
select pg_temp.u(951), pg_temp.u(101), pg_temp.u(203), pg_temp.u(901),
       jsonb_build_object('kind', p.kind, 'name', p.name, 'sessions', p.sessions, 'validity_days', p.validity_days,
                          'category_ids', to_jsonb(p.category_ids)),
       1, public.workspace_today(pg_temp.u(101)) - 1, public.workspace_today(pg_temp.u(101)) + 179, 'active', 'grant', pg_temp.u(201), 'bought at the desk'
  from public.session_entitlement_products p where p.id = pg_temp.u(901);
select is(pg_temp.f(pg_temp.book(3, 1023, 706, 203), 'state'), 'booked', 'having bought a pass, they take the place held for them');
select is((select sessions_left from public.session_entitlements where id = pg_temp.u(951)), 0, 'and it pays for it');

-- ── an offer that lapses goes to nobody silently; the job lets it go ──
select set_config('t.b7', pg_temp.book(2, 1024, 707, 202), false);
select pg_temp.book(4, 1025, 707, 204);
select pg_temp.cancel(2, 1026, pg_temp.f(current_setting('t.b7'), 'booking_id')::uuid);
select is(pg_temp.state_of(707, 204), 'offered', 'the place is held for the next person');
update public.session_bookings set offered_until = now() - interval '1 minute'
 where session_id = pg_temp.u(707) and member_id = pg_temp.u(204);
select is(pg_temp.book(4, 1027, 707, 204), 'ERR DKO08 {"reason": "offer_expired"}', 'a lapsed offer is not taken');
select is((public.session_offers_tick() ->> 'offers_lapsed')::int, 1, 'the job lets the lapsed offer go');
select is(pg_temp.state_of(707, 204), 'cancelled', 'and the place is free again');
select is((public.session_offers_tick() ->> 'offers_lapsed')::int, 0, 'run again, it finds nothing more');

-- ── a class below its smallest number is called off at its check time ──
insert into public.setting_values (scope, workspace_id, key, value)
values ('workspace', pg_temp.u(101), 'sessions.min_participants', '2'::jsonb);
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state)
values (pg_temp.u(708), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.u(401),
        date_trunc('minute', now()) + interval '90 minutes', date_trunc('minute', now()) + interval '150 minutes', 5, 'single', 'scheduled');
select pg_temp.book(3, 1028, 708, 203);
select cmp_ok((public.session_offers_tick() ->> 'sessions_called_off')::int, '>=', 1, 'the job calls off a class below two');
select is((select state || ':' || state_reason from public.sessions where id = pg_temp.u(708)), 'cancelled:below_minimum',
          'the class is cancelled, saying why');
select is(pg_temp.state_of(708, 203), 'cancelled', 'its booking is cancelled');
select is((select count(*)::int from public.session_notices where session_id = pg_temp.u(708) and kind = 'session_called_off'), 1,
          'the person is told once');

-- ── a course: every session or none ──
insert into public.session_course_series (id, workspace_id, service_id, title, occurrences)
values (pg_temp.u(801), pg_temp.u(101), pg_temp.u(301), 'Yoga for beginners', 3);
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, course_series_id, starts_at, ends_at, capacity,
                             origin, state)
select pg_temp.u(710 + n), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.u(401), pg_temp.u(801),
       date_trunc('hour', now()) + make_interval(days => 7 + n), date_trunc('hour', now()) + make_interval(days => 7 + n, hours => 1),
       case when n = 3 then 1 else 5 end, 'single', 'scheduled'
  from generate_series(1, 3) n;
-- the staff book one evening alone; a person books the course
select pg_temp.book(1, 1029, 713, 204);
select is(pg_temp.run_as(2, format('select public.book_course_once(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(1030),
          pg_temp.u(801), pg_temp.u(202))),
          'ERR DKO08 ' || (select jsonb_build_object('reason', 'full', 'starts_at', s.starts_at)::text from public.sessions s where s.id = pg_temp.u(713)),
          'a course whose last session is full is refused, with its date');
select is((select count(*)::int from public.session_bookings where member_id = pg_temp.u(202)
                                                              and session_id in (pg_temp.u(711), pg_temp.u(712), pg_temp.u(713))), 0,
          'and none of its sessions is booked');
select is(pg_temp.f(pg_temp.run_as(3, format('select public.book_course_once(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(1031),
          pg_temp.u(801), pg_temp.u(203))), 'sessions'),
          'ERR DKO08 ' || (select jsonb_build_object('reason', 'full', 'starts_at', s.starts_at)::text from public.sessions s where s.id = pg_temp.u(713)),
          'the same for anyone while it is full');

-- ── a person's own sessions are in their data export (1080) ──
select is(pg_temp.run_as(3, format('select (select count(*) from jsonb_array_elements(public.export_my_data(%L) -> ''session_bookings''))::text', pg_temp.u(101))),
          (select count(*)::text from public.session_bookings where member_id = pg_temp.u(203)),
          'a person exports every booking they hold or held');
select is(pg_temp.run_as(3, format('select (select count(*) from jsonb_array_elements(public.export_my_data(%L) -> ''session_notices''))::text', pg_temp.u(101))),
          (select count(*)::text from public.session_notices where member_id = pg_temp.u(203)),
          'and what they were told about them');
select is(pg_temp.run_as(3, format('select public.export_my_data(%L) -> ''session_bookings'' @> jsonb_build_array(jsonb_build_object(''member_id'', %L))', pg_temp.u(101), pg_temp.u(202))),
          'false', 'never another person''s');

select is(pg_temp.run_as(2, format('select taken || ''/'' || waiting from public.session_places_v1(%L, now(), now() + interval ''30 days'') where session_id = %L', pg_temp.u(101), pg_temp.u(713))),
          '1/0', 'a member reads how many places of a session are taken');
select is(pg_temp.run_as(2, format('select count(*)::text from public.session_places_v1(%L, now(), now() + interval ''1 year'')', pg_temp.u(101))),
          '0', 'never more than two months at once');

update public.members set status = 'exited' where id = pg_temp.u(204);
select is(pg_temp.run_as(4, format('select count(*)::text from public.session_places_v1(%L, now(), now() + interval ''30 days'')', pg_temp.u(101))),
          '0', 'a person who left the business reads no places');
select is(pg_temp.run_as(1, format('select public.book_session_once(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(1040), pg_temp.u(712), pg_temp.u(204))),
          'ERR DKO08 {"reason": "not_allowed"}', 'and nobody books for them');

select * from finish();
rollback;
