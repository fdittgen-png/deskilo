-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3635 (studio S6, slice 2): a check-in that came too late is a correction to review.
--   * session_late_check_in_v1: a no-show of a closed session is asked about by the person (their own place) or by staff
--     who check people in (anyone's); the request is one pending event per place, asked again or replayed it answers
--     the same. Refused: someone else's place without the right (unknown), an attendance still open (not_closed), a
--     place that is not a no-show (not_no_show), a place already reviewed (reviewed).
--   * Accepted: the place is attended and the use it spent comes back once -- a second confirmation and a second give
--     back change nothing. Refused: the no-show stays, and its use stays spent. Rolled back.
begin;
select plan(24);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00036352' || lpad(n::text, 4, '0'))::uuid;
$$;
-- as person n: the statement's text, or the refusal's state and reason
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || (nullif(d, '')::jsonb ->> 'reason'), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
-- the late check-in of booking b asked by person n with request r, kept as the setting t.<key>
create function pg_temp.ask(p_key text, n int, p_request int, p_booking int) returns void language plpgsql as $f$
declare v_sql text := format('select public.session_late_check_in_v1(%L, %L, %L)::text',
                             pg_temp.u(101), pg_temp.u(p_request), pg_temp.u(p_booking));
begin
  perform set_config('t.' || p_key, pg_temp.run_as(n, v_sql), true);
end $f$;
create function pg_temp.got(p_key text, p_field text) returns text language sql as $f$
  select case when current_setting('t.' || p_key) like 'ERR%' then current_setting('t.' || p_key)
              else current_setting('t.' || p_key)::jsonb ->> p_field end
$f$;
create function pg_temp.state(p_booking int) returns text language sql as $f$
  select state from public.session_bookings where id = pg_temp.u(p_booking)
$f$;
create function pg_temp.left_of(p_entitlement int) returns int language sql as $f$
  select sessions_left from public.session_entitlements where id = pg_temp.u(p_entitlement)
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 the owner, 2 Bruno, 3 Chloé, 4 Dina, 6 an administrator (checks people in by default)
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'late3635-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 7) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Studio Late', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "sessions": true, "sessionPasses": true, "invoiceCreditNotes": true, "standaloneInvoicing": true}', '{"member": ["makeReservations"]}'),
  (pg_temp.u(102), 'Studio Door', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(7),
   '{"services": true, "sessions": true}', '{"member": ["makeReservations"]}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '2026-01-01'),
  (pg_temp.u(206), pg_temp.u(101), pg_temp.u(6), false, true, 'active', '2026-01-01'),
  (pg_temp.u(207), pg_temp.u(102), pg_temp.u(7), true, true, 'active', '2026-01-01'),
  (pg_temp.u(208), pg_temp.u(102), pg_temp.u(2), false, false, 'active', '2026-01-01');
-- the second studio checks people in at the door only
insert into public.setting_values (scope, workspace_id, key, value)
values ('workspace', pg_temp.u(102), 'sessions.self_check_in_minutes', '0'::jsonb);
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 0, 60, 'class', 5, 'on_site'),
  (pg_temp.u(302), pg_temp.u(102), 'Barre', 0, 60, 'class', 5, 'on_site');
insert into public.session_rule_versions (workspace_id, service_id, version, rules) values
  (pg_temp.u(101), pg_temp.u(301), 1, '{"no_show_cost": "credit"}');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Studio 1', 'yoga', 12),
  (pg_temp.u(402), pg_temp.u(102), 'Studio 2', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana'), (pg_temp.u(502), pg_temp.u(102), 'Eva');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301)), (pg_temp.u(102), pg_temp.u(502), pg_temp.u(302));
-- 711 ended three hours ago, its attendance closed; 712 under way; 713 ended ten minutes ago (its attendance still
-- open); 714 under way in the studio that checks people in at the door only
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state) values
  (pg_temp.u(711), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.u(401),
   date_trunc('minute', now()) - make_interval(hours => 4), date_trunc('minute', now()) - make_interval(hours => 3), 5, 'single', 'completed'),
  (pg_temp.u(712), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.u(401),
   now() - interval '5 minutes', now() + interval '55 minutes', 5, 'single', 'scheduled'),
  (pg_temp.u(713), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.u(401),
   now() - interval '70 minutes', now() - interval '10 minutes', 5, 'single', 'scheduled'),
  (pg_temp.u(714), pg_temp.u(102), pg_temp.u(302), pg_temp.u(502), pg_temp.u(402),
   now() - interval '5 minutes', now() + interval '55 minutes', 5, 'single', 'scheduled');
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, quota_period, quota, validity_days,
                                                 category_ids, price_minor, currency) values
  (pg_temp.u(901), pg_temp.u(101), 'session_pass', 'Ten classes', 10, null, null, 180, '{}', 12000, 'EUR');
insert into public.session_entitlements (id, workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                         state, source_kind, granted_by_member_id, grant_reason)
select pg_temp.u(950 + n), pg_temp.u(101), pg_temp.u(200 + n), pg_temp.u(901),
       jsonb_build_object('kind', p.kind, 'name', p.name, 'sessions', p.sessions, 'validity_days', p.validity_days,
                          'category_ids', to_jsonb(p.category_ids)),
       9, public.workspace_today(pg_temp.u(101)) - 1, public.workspace_today(pg_temp.u(101)) + 179, 'active', 'grant', pg_temp.u(201), 'welcome'
  from public.session_entitlement_products p, generate_series(2, 3) n where p.id = pg_temp.u(901);
-- 811 Bruno and 812 Chloé did not come to the closed class (each spent a use); 813 Dina came; 815 Bruno is marked not
-- come in the class under way, 816 Chloé is booked in it; 817 Bruno is booked in the class that just ended; 818 Bruno
-- is booked at the door-only studio
insert into public.session_bookings (id, workspace_id, session_id, member_id, state, rule_version, checked_in_at, checked_in_via) values
  (pg_temp.u(811), pg_temp.u(101), pg_temp.u(711), pg_temp.u(202), 'no_show', 1, null, null),
  (pg_temp.u(812), pg_temp.u(101), pg_temp.u(711), pg_temp.u(203), 'no_show', 1, null, null),
  (pg_temp.u(813), pg_temp.u(101), pg_temp.u(711), pg_temp.u(204), 'attended', 1, now() - make_interval(hours => 4), 'roster'),
  (pg_temp.u(815), pg_temp.u(101), pg_temp.u(712), pg_temp.u(202), 'no_show', 1, null, null),
  (pg_temp.u(816), pg_temp.u(101), pg_temp.u(712), pg_temp.u(203), 'booked', 1, null, null),
  (pg_temp.u(817), pg_temp.u(101), pg_temp.u(713), pg_temp.u(202), 'booked', 1, null, null),
  (pg_temp.u(818), pg_temp.u(102), pg_temp.u(714), pg_temp.u(208), 'booked', 1, null, null);
insert into public.session_entitlement_uses (workspace_id, entitlement_id, booking_id, period_date) values
  (pg_temp.u(101), pg_temp.u(952), pg_temp.u(811), public.workspace_today(pg_temp.u(101))),
  (pg_temp.u(101), pg_temp.u(953), pg_temp.u(812), public.workspace_today(pg_temp.u(101)));

-- ── asking ──────────────────────────────────────────────────────────────────────────────────────────────────────────
do $$ begin perform pg_temp.ask('a', 2, 1101, 811); end $$;
select is(pg_temp.got('a', 'pending'), 'true', 'Bruno asks for his own no-show to count: the request waits for a decision');
select is((select status || ' ' || (actor_member_id = pg_temp.u(202))::text || ' ' || (subject_member_id = pg_temp.u(202))::text
                  || ' ' || (payload ->> 'via')
             from public.events where id = pg_temp.got('a', 'event_id')::uuid),
          'pending true true me', 'a pending event, asked by Bruno, about Bruno, from the app');
select is(pg_temp.state(811), 'no_show', 'nothing moves before the decision');
do $$ begin perform pg_temp.ask('a2', 2, 1101, 811); end $$;
select is(pg_temp.got('a2', 'replayed') || ' ' || (pg_temp.got('a2', 'event_id') = pg_temp.got('a', 'event_id'))::text,
          'true true', 'the same request sent again answers the same event');
do $$ begin perform pg_temp.ask('a3', 2, 1102, 811); end $$;
select is((pg_temp.got('a3', 'event_id') = pg_temp.got('a', 'event_id'))::text, 'true',
          'asked again with another request, the open request answers: one per place');
select is((select count(*)::int from public.events where type = 'session_late_check_in' and payload ->> 'booking_id' = pg_temp.u(811)::text),
          1, 'and there is one event');
do $$ begin perform pg_temp.ask('b', 6, 1103, 812); end $$;
select is(pg_temp.got('b', 'pending') || ' ' || (select payload ->> 'via' from public.events where id = pg_temp.got('b', 'event_id')::uuid),
          'true roster', 'staff who check people in ask for Chloé, from the roster');

-- ── refusals ────────────────────────────────────────────────────────────────────────────────────────────────────────
do $$ begin perform pg_temp.ask('r1', 3, 1104, 811); end $$;
select is(pg_temp.got('r1', 'x'), 'ERR DKO14 unknown', 'Chloé, without the right, cannot ask for Bruno''s place');
do $$ begin perform pg_temp.ask('r2', 2, 1105, 815); end $$;
select is(pg_temp.got('r2', 'x'), 'ERR DKO14 not_closed', 'while the attendance is open the person is checked in, not reviewed');
do $$ begin perform pg_temp.ask('r3', 4, 1106, 813); end $$;
select is(pg_temp.got('r3', 'x'), 'ERR DKO14 not_no_show', 'a place that came is not a no-show');

-- ── accepted: attended, the use back once ───────────────────────────────────────────────────────────────────────────
do $$ begin perform pg_temp.run_as(1, format('select public.respond_to_event(%L, true)::text', pg_temp.got('a', 'event_id'))); end $$;
select is((select status from public.events where id = pg_temp.got('a', 'event_id')::uuid), 'confirmed', 'the owner accepts');
select is(pg_temp.state(811), 'attended', 'the no-show becomes attended');
select is((select checked_in_via || ' ' || (checked_in_by = pg_temp.u(202))::text from public.session_bookings where id = pg_temp.u(811)),
          'me true', 'checked in by the person who asked, by the path it was asked from');
select is(pg_temp.left_of(952), 10, 'the use it spent comes back');
select is((select state from public.session_entitlement_uses where booking_id = pg_temp.u(811)), 'given_back', 'the use is given back');
select is((select payload -> 'applied' ->> 'given_back' from public.events where id = pg_temp.got('a', 'event_id')::uuid), 'true',
          'the event records what was done');
select is(pg_temp.run_as(6, format('select public.respond_to_event(%L, true)::text', pg_temp.got('a', 'event_id'))),
          'ERR DKD01', 'a second acceptance is refused');
do $$
begin
  -- a second confirmation reaching the trigger anyway changes nothing
  update public.events set status = 'pending' where id = pg_temp.got('a', 'event_id')::uuid;
  update public.events set status = 'confirmed' where id = pg_temp.got('a', 'event_id')::uuid;
  perform public.session_entitlement_give_back(pg_temp.u(101), pg_temp.u(811));
end $$;
select is(pg_temp.left_of(952), 10, 'a second confirmation and a second give back return nothing more');
do $$ begin perform pg_temp.ask('a4', 2, 1107, 811); end $$;
select is(pg_temp.got('a4', 'x'), 'ERR DKO14 reviewed', 'a reviewed place is not asked about again');
do $$ begin perform pg_temp.ask('a5', 2, 1101, 811); end $$;
select is(pg_temp.got('a5', 'replayed') || ' ' || pg_temp.left_of(952)::text, 'true 10', 'the first request replayed gives nothing back');

-- ── refused: the no-show stays ──────────────────────────────────────────────────────────────────────────────────────
do $$ begin perform pg_temp.run_as(1, format('select public.respond_to_event(%L, false)::text', pg_temp.got('b', 'event_id'))); end $$;
select is((select status from public.events where id = pg_temp.got('b', 'event_id')::uuid) || ' ' || pg_temp.state(812),
          'rejected no_show', 'refused, the no-show stays');
select is(pg_temp.left_of(953), 9, 'and its use stays spent');
do $$ begin perform pg_temp.ask('b2', 6, 1108, 812); end $$;
select is(pg_temp.got('b2', 'x'), 'ERR DKO14 reviewed', 'a refused place is not asked about again');
select ok(not has_function_privilege('anon', 'public.session_late_check_in_v1(uuid, uuid, uuid)', 'execute'),
          'an anonymous caller may not ask');

select * from finish();
rollback;
