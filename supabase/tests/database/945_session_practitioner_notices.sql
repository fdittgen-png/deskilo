-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3639 (studio S10, the practitioner's notices): whoever teaches a session is told when someone takes a place after
-- its cancellation deadline, when someone cancels their own place after it, and when the session is called off for
-- fewer people than its smallest number -- once each, in the transaction that made it true. A booking in time, a
-- practitioner with no linked member and a practitioner's own booking tell nobody. Just before the send the job judges
-- again: a late booking cancelled since is dropped as superseded, a notice whose session another practitioner now
-- teaches goes to nobody, a kind the practitioner turned off is dropped as declined. A sent notice is one account
-- entry, read only by the practitioner; the three choices are offered only to whoever teaches. Nothing is written with
-- the notices off. Rolled back.
begin;
select plan(25);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00009453' || lpad(n::text, 4, '0'))::uuid;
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
-- the states of [p_member]'s notices of [p_kind], sorted (one transaction: they share their creation time)
create function pg_temp.notices(p_member int, p_kind text) returns text language sql as $f$
  select coalesce(string_agg(st, ',' order by st), 'none')
    from (select state || coalesce(':' || dropped_reason, '') st from public.session_notices
           where member_id = pg_temp.u(p_member) and kind = p_kind) n
$f$;
grant execute on all functions in schema pg_temp to authenticated;

do $setup$
begin
  -- no push configured on this installation: the account entry is what is checked here
  delete from public.push_config;
end
$setup$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'teach9453-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 7) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Studio Teachers', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "sessions": true, "sessionNotices": true}', '{"member": ["makeReservations"]}');
-- 202-204 people who book; 206 and 207 teach
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n = 1, 'active', '2026-01-01'
  from unnest(array[1, 2, 3, 4, 6, 7]) n;
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery,
                             session_cancel_hours, session_min_participants) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 0, 60, 'class', 6, 'on_site', 12, null),
  (pg_temp.u(302), pg_temp.u(101), 'Pilates', 0, 60, 'class', 6, 'on_site', 12, 2);
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Studio 1', 'yoga', 12), (pg_temp.u(402), pg_temp.u(101), 'Studio 2', 'yoga', 12);
-- Ana is member 206, Ben member 207, Cleo is nobody's account
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana', pg_temp.u(206)), (pg_temp.u(502), pg_temp.u(101), 'Ben', pg_temp.u(207)),
  (pg_temp.u(503), pg_temp.u(101), 'Cleo', null);
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
select pg_temp.u(101), pg_temp.u(p), pg_temp.u(s) from unnest(array[501, 502, 503]) p, unnest(array[301, 302]) s;
-- 711: Ana's Yoga in two hours, inside its 12-hour deadline; 712: hers in three days; 713: her Pilates in one hour, two
-- people at least and nobody booked; 714: Cleo's Yoga in four hours; 715: Ben's Yoga in five hours
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state)
select pg_temp.u(700 + n), pg_temp.u(101), pg_temp.u(svc), pg_temp.u(pr), pg_temp.u(room),
       date_trunc('hour', now()) + start_after, date_trunc('hour', now()) + start_after + interval '1 hour',
       6, 'single', 'scheduled'
  from (values (11, 301, 501, 401, interval '2 hours'), (12, 301, 501, 401, interval '3 days'),
               (13, 302, 501, 402, interval '1 hour'), (14, 301, 503, 402, interval '4 hours'),
               (15, 301, 502, 401, interval '5 hours')) v(n, svc, pr, room, start_after);

-- ── a place taken or given back late is told to whoever teaches, once ──────────────────────────────────────────────
select ok(pg_temp.book(2, 9001, 711, 202) like '{%', 'a person books a class starting in two hours');
select is(pg_temp.notices(206, 'session_booked_late'), 'queued', 'its teacher is told: a place taken after the deadline');
select ok((select n.booking_id is not null and n.session_id = pg_temp.u(711) and n.due_at <= now()
             from public.session_notices n where n.member_id = pg_temp.u(206) and n.kind = 'session_booked_late'),
  'the notice names the booking and the session, and is due at once');
select is(pg_temp.book(2, 9001, 711, 202) like '%"replayed": true%', true, 'the same request answers again');
select is(pg_temp.notices(206, 'session_booked_late'), 'queued', 'and writes nothing more');
select ok(pg_temp.book(3, 9002, 712, 203) like '{%', 'a person books a class in three days');
select is((select count(*)::int from public.session_notices where session_id = pg_temp.u(712) and member_id = pg_temp.u(206)), 0,
  'a booking in time tells the teacher nothing');
select ok(pg_temp.book(3, 9003, 711, 203) like '{%', 'another person takes a place in the class of two hours');
select ok(pg_temp.run_as(3, format('select public.cancel_session_booking(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(9004),
            (select id from public.session_bookings where session_id = pg_temp.u(711) and member_id = pg_temp.u(203))))
          like '%"late": true%',
  'and cancels it after the deadline');
select is(pg_temp.notices(206, 'session_cancelled_late'), 'queued', 'its teacher is told of the late cancellation');
select ok(pg_temp.book(6, 9005, 711, 206) like '{%', 'the teacher takes a place in their own class');
select is(pg_temp.notices(206, 'session_booked_late'), 'queued,queued', 'and is not told what they did themselves');
select ok(pg_temp.book(4, 9006, 714, 204) like '{%', 'a person books late in a class whose teacher has no account');
select is((select count(*)::int from public.session_notices where session_id = pg_temp.u(714) and kind like '%_late'), 0,
  'nobody is told');

-- ── a class below its smallest number ─────────────────────────────────────────────────────────────────────────────
select lives_ok($$select public.session_offers_tick()$$, 'the minute''s check runs');
select is((select state || ':' || state_reason from public.sessions where id = pg_temp.u(713)), 'cancelled:below_minimum',
  'the class nobody booked is called off');
select lives_ok($$select public.session_offers_tick()$$, 'and runs again');
select is((select string_agg(n.state || ':' || coalesce(n.booking_id::text, 'no booking'), ',') from public.session_notices n
            where n.member_id = pg_temp.u(206) and n.kind = 'session_below_minimum' and n.session_id = pg_temp.u(713)),
  'queued:no booking', 'its teacher is told once, about the whole session');

-- ── choices, then the job judges again ────────────────────────────────────────────────────────────────────────────
select is(pg_temp.run_as(6, format('select public.session_notice_choice_set_v1(%L, %L, false)::text', pg_temp.u(101),
                                   'session_cancelled_late'))::jsonb,
  '[{"kind": "session_booked", "enabled": true}, {"kind": "session_reminder", "enabled": true},
    {"kind": "session_booked_late", "enabled": true}, {"kind": "session_cancelled_late", "enabled": false},
    {"kind": "session_below_minimum", "enabled": true}]'::jsonb,
  'whoever teaches is offered the three kinds and turns late cancellations off');
select is(jsonb_array_length(pg_temp.run_as(2, format('select public.session_notice_choices_v1(%L)::text', pg_temp.u(101)))::jsonb), 2,
  'someone who does not teach is offered only their own two');
select ok(pg_temp.book(4, 9007, 715, 204) like '{%' and pg_temp.notices(207, 'session_booked_late') = 'queued',
  'a late booking in Ben''s class is queued for Ben');
update public.sessions set practitioner_id = pg_temp.u(503) where id = pg_temp.u(715);
select lives_ok($$select public.session_notices_dispatch()$$, 'Cleo takes Ben''s class; the job runs');
select is(pg_temp.notices(206, 'session_booked_late') || '/' || pg_temp.notices(206, 'session_cancelled_late') || '/'
          || pg_temp.notices(206, 'session_below_minimum') || '/' || pg_temp.notices(207, 'session_booked_late'),
  'dropped:superseded,sent/dropped:declined/sent/dropped:no_recipient',
  'a booking since cancelled is superseded, a kind turned off declined, a class taught by another told to nobody');
select is(pg_temp.run_as(6, format('select string_agg(type, %L order by type) from public.events where subject_member_id = %L and type in (%L, %L)',
            ',', pg_temp.u(206), 'session_booked_late', 'session_below_minimum'))
          || '/' || pg_temp.run_as(2, format('select count(*)::text from public.events where subject_member_id = %L', pg_temp.u(206))),
  'session_below_minimum,session_booked_late/0',
  'one account entry of each, read by the teacher and by nobody else');

-- ── nothing with the notices off ──────────────────────────────────────────────────────────────────────────────────
update public.workspaces set feature_flags = feature_flags || '{"sessionNotices": false}' where id = pg_temp.u(101);
select ok(pg_temp.book(4, 9008, 711, 204) like '{%'
          and (select count(*)::int from public.session_notices where booking_id =
                 (select id from public.session_bookings where session_id = pg_temp.u(711) and member_id = pg_temp.u(204))) = 0,
  'with the notices off a late booking tells nobody');

select * from finish();
rollback;
