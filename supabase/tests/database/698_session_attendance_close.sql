-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3635 (studio S6): the attendance of a session closes after its end and the business's close minutes. Whoever did
-- not come is then a no-show under the no-show rule their booking was made under: with "nothing" the session the
-- booking used comes back, once; with "credit" it stays spent. Who came stays attended, the session is completed, a
-- second run changes nothing, a session still within its close minutes is left open, and nothing is checked in or
-- marked after the close. Rolled back.
begin;
select plan(13);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00003635' || lpad(n::text, 4, '0'))::uuid;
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
    v := 'ERR ' || sqlstate || coalesce(' ' || (nullif(d, '')::jsonb ->> 'reason'), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
create function pg_temp.state(p_booking int) returns text language sql as $f$
  select state from public.session_bookings where id = pg_temp.u(p_booking)
$f$;
create function pg_temp.left_of(p_entitlement int) returns int language sql as $f$
  select sessions_left from public.session_entitlements where id = pg_temp.u(p_entitlement)
$f$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'close3635-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Studio Close', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "sessions": true, "sessionPasses": true, "invoiceCreditNotes": true, "standaloneInvoicing": true}', '{"member": ["makeReservations"]}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '2026-01-01'),
  (pg_temp.u(205), pg_temp.u(101), pg_temp.u(5), false, false, 'active', '2026-01-01');
-- two services: Yoga keeps the business's rule (credit), Pilates gives a no-show's session back (nothing)
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 0, 60, 'class', 5, 'on_site'),
  (pg_temp.u(302), pg_temp.u(101), 'Pilates', 0, 60, 'class', 5, 'on_site');
insert into public.session_rule_versions (workspace_id, service_id, version, rules) values
  (pg_temp.u(101), pg_temp.u(301), 1, '{"no_show_cost": "credit"}'),
  (pg_temp.u(101), pg_temp.u(302), 1, '{"no_show_cost": "nothing"}');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Studio 1', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values (pg_temp.u(501), pg_temp.u(101), 'Ana');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301)), (pg_temp.u(101), pg_temp.u(501), pg_temp.u(302));
-- Yoga ended three hours ago (711), Pilates two hours ago (712), Yoga ended ten minutes ago (713, within the close)
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state) values
  (pg_temp.u(711), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.u(401),
   date_trunc('minute', now()) - make_interval(hours => 4), date_trunc('minute', now()) - make_interval(hours => 3), 5, 'single', 'scheduled'),
  (pg_temp.u(712), pg_temp.u(101), pg_temp.u(302), pg_temp.u(501), pg_temp.u(401),
   date_trunc('minute', now()) - make_interval(hours => 2, mins => 50), date_trunc('minute', now()) - make_interval(hours => 1, mins => 50), 5, 'single', 'scheduled'),
  (pg_temp.u(713), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.u(401),
   date_trunc('minute', now()) - make_interval(hours => 1, mins => 10), date_trunc('minute', now()) - make_interval(mins => 10), 5, 'single', 'scheduled');
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, quota_period, quota, validity_days,
                                                 category_ids, price_minor, currency) values
  (pg_temp.u(901), pg_temp.u(101), 'session_pass', 'Ten classes', 10, null, null, 180, '{}', 12000, 'EUR');
insert into public.session_entitlements (id, workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                         state, source_kind, granted_by_member_id, grant_reason)
select pg_temp.u(950 + n), pg_temp.u(101), pg_temp.u(200 + n), pg_temp.u(901),
       jsonb_build_object('kind', p.kind, 'name', p.name, 'sessions', p.sessions, 'validity_days', p.validity_days,
                          'category_ids', to_jsonb(p.category_ids)),
       9, public.workspace_today(pg_temp.u(101)) - 1, public.workspace_today(pg_temp.u(101)) + 179, 'active', 'grant', pg_temp.u(201), 'welcome'
  from public.session_entitlement_products p, generate_series(2, 5) n where p.id = pg_temp.u(901);
-- 811 Yoga not come, 812 Yoga came, 813 Pilates not come, 814 Pilates marked not come by staff, 815 the open Yoga
insert into public.session_bookings (id, workspace_id, session_id, member_id, state, rule_version, checked_in_at, checked_in_via) values
  (pg_temp.u(811), pg_temp.u(101), pg_temp.u(711), pg_temp.u(202), 'booked', 1, null, null),
  (pg_temp.u(812), pg_temp.u(101), pg_temp.u(711), pg_temp.u(203), 'attended', 1, now() - make_interval(hours => 4), 'roster'),
  (pg_temp.u(813), pg_temp.u(101), pg_temp.u(712), pg_temp.u(204), 'booked', 1, null, null),
  (pg_temp.u(814), pg_temp.u(101), pg_temp.u(712), pg_temp.u(205), 'no_show', 1, null, null),
  (pg_temp.u(815), pg_temp.u(101), pg_temp.u(713), pg_temp.u(202), 'booked', 1, null, null);
insert into public.session_entitlement_uses (workspace_id, entitlement_id, booking_id, period_date)
select pg_temp.u(101), pg_temp.u(950 + n), pg_temp.u(810 + n - 1), public.workspace_today(pg_temp.u(101))
  from generate_series(2, 5) n;

select cmp_ok(public.session_attendance_close_tick(), '>=', 2, 'the job closes the sessions past their close');
select is(pg_temp.state(811), 'no_show', 'whoever did not come is a no-show');
select is(pg_temp.left_of(952), 9, 'under credit the session it used stays spent');
select is(pg_temp.state(812), 'attended', 'whoever came stays attended');
select is(pg_temp.state(813), 'no_show', 'a Pilates place nobody came to is a no-show');
select is(pg_temp.left_of(954), 10, 'under nothing its session comes back');
select is(pg_temp.left_of(955), 10, 'and so does that of a place staff marked as not come');
select is((select string_agg(state, ',' order by id) from public.sessions where id in (pg_temp.u(711), pg_temp.u(712), pg_temp.u(713))),
          'completed,completed,scheduled', 'the closed sessions are completed; the other stays scheduled');
select is(pg_temp.state(815), 'booked', 'and its place is left as it is');
select is(public.session_attendance_close_tick(), 0, 'a second run closes nothing');
select is(pg_temp.left_of(954), 10, 'and gives nothing back twice');
select is(pg_temp.run_as(1, format('select public.session_check_in_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(1101), pg_temp.u(811))),
          'ERR DKO14 closed', 'nothing is checked in after the close');
select is(pg_temp.run_as(1, format('select public.session_mark_attendance_v1(%L, %L, %L, true)::text', pg_temp.u(101), pg_temp.u(1102), pg_temp.u(811))),
          'ERR DKO14 closed', 'nor marked');

select * from finish();
rollback;
