-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3634 (1144, 1147): my_sessions_page_v1 -- the person's own session bookings, read like their place bookings: a confirmed
-- class and a waiting one each as they stand, the check-in only where the host opens it, nobody else's row, nothing of a
-- business whose sessions are off, and no read without a signed-in person. Each row names who leads the class (1337, 1339):
-- to a member the lead and the others only when they agreed to be shown, as the class card names them. Rolled back.
begin;
select plan(22);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00003634' || lpad(n::text, 4, '0'))::uuid;
$$;
-- as person n: the page read over the two days around now, or the error's state
create function pg_temp.page(n int, p_direction text default 'asc') returns jsonb language plpgsql as $f$
declare v jsonb;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  v := public.my_sessions_page_v1(now() - interval '1 day', now() + interval '1 day', null, p_direction);
  execute 'reset role';
  return v;
exception when others then
  execute 'reset role';
  return jsonb_build_object('error', sqlstate);
end $f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 owner of the studio, 2 Bruno (a member of both studios), 3 the owner of the second studio
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'mysessions3634-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Studio Me', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"services": true, "sessions": true}'),
  (pg_temp.u(102), 'Studio Off', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(3), '{"services": true, "sessions": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(102), pg_temp.u(3), true, true, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(102), pg_temp.u(2), false, false, 'active', '2026-01-01');
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 1500, 60, 'class', 12, 'online'),
  (pg_temp.u(302), pg_temp.u(102), 'Pilates', 1500, 60, 'class', 12, 'online');
insert into public.session_practitioners (id, workspace_id, display_name) values
  (pg_temp.u(501), pg_temp.u(101), 'Dalia'),
  (pg_temp.u(502), pg_temp.u(102), 'Ana');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301)),
  (pg_temp.u(102), pg_temp.u(502), pg_temp.u(302));
-- a class under way now (its check-in is open), one tomorrow morning (full: Bruno waits), one in the other studio
insert into public.sessions (id, workspace_id, service_id, practitioner_id, starts_at, ends_at, capacity, origin, state) values
  (pg_temp.u(601), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), now() - interval '5 minutes', now() + interval '55 minutes', 8, 'single', 'scheduled'),
  (pg_temp.u(602), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), now() + interval '20 hours', now() + interval '21 hours', 1, 'single', 'scheduled'),
  (pg_temp.u(603), pg_temp.u(102), pg_temp.u(302), pg_temp.u(502), now() + interval '2 hours', now() + interval '3 hours', 8, 'single', 'scheduled');
insert into public.session_bookings (id, workspace_id, session_id, member_id, state, waiting_position) values
  (pg_temp.u(701), pg_temp.u(101), pg_temp.u(601), pg_temp.u(202), 'booked', null),
  (pg_temp.u(702), pg_temp.u(101), pg_temp.u(602), pg_temp.u(201), 'booked', null),
  (pg_temp.u(703), pg_temp.u(101), pg_temp.u(602), pg_temp.u(202), 'waiting', 1),
  (pg_temp.u(704), pg_temp.u(102), pg_temp.u(603), pg_temp.u(204), 'booked', null);
-- the second studio turns its sessions off: Bruno's booking there is no longer read
update public.workspaces set feature_flags = feature_flags || '{"sessions": false}' where id = pg_temp.u(102);

select is(jsonb_array_length(pg_temp.page(2) -> 'items'), 2, 'Bruno reads his two bookings: the class under way and the one he waits for');
select is((pg_temp.page(2) -> 'items' -> 0 ->> 'state'), 'booked', 'the confirmed class comes first, as booked');
select is((pg_temp.page(2) -> 'items' -> 0 ->> 'can_check_in')::boolean, true, 'the host opens its check-in: the class is under way');
select is((pg_temp.page(2) -> 'items' -> 1 ->> 'state') || ' ' || (pg_temp.page(2) -> 'items' -> 1 ->> 'waiting_position'), 'waiting 1',
          'the waiting place is its own state, with its position');
select is((pg_temp.page(2) -> 'items' -> 1 ->> 'can_check_in')::boolean, false, 'a waiting place never opens a check-in');
select is((pg_temp.page(2, 'desc') -> 'items' -> 0 ->> 'id'), pg_temp.u(703)::text, 'read newest first, the waiting place leads');
select is(jsonb_array_length(pg_temp.page(1) -> 'items'), 1, 'the owner reads only their own booking, never Bruno''s');
select is(jsonb_array_length(pg_temp.page(3) -> 'items'), 0, 'a business whose sessions are off is read for nobody');
select is((pg_temp.page(2) ->> 'schema_version')::int, 1, 'the page names its version');
select is((pg_temp.page(2) -> 'items' -> 0 ->> 'member_id'), pg_temp.u(202)::text,
          '1147: each row names the person''s own membership of its business, which an offered place is booked for');
select is((select string_agg(distinct e ->> 'member_id', ',')
             from jsonb_array_elements(pg_temp.page(1) -> 'items') e),
          pg_temp.u(201)::text,
          '1147: the owner, booked in the class Bruno waits for, reads only their own membership -- never Bruno''s');
select ok(not has_function_privilege('anon', 'public.my_sessions_page_v1(timestamptz, timestamptz, uuid, text, timestamptz, uuid)', 'execute'),
          'an anonymous caller may not ask');

-- ── who leads the class: Dalia leads it, Emil agreed to be shown, Ada did not ──
insert into public.session_practitioners (id, workspace_id, display_name, public_consent) values
  (pg_temp.u(503), pg_temp.u(101), 'Emil', true),
  (pg_temp.u(504), pg_temp.u(101), 'Ada', false);
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(503), pg_temp.u(301));
insert into public.session_leaders (workspace_id, session_id, practitioner_id, role, position)
select pg_temp.u(101), pg_temp.u(s), pg_temp.u(l.who), l.role, l.place
  from generate_series(601, 602) s, (values (503, 'teacher', 1), (504, 'organiser', 2)) l(who, role, place);
-- the names and roles person n reads for the class s, in their order
create function pg_temp.led(n int, s int) returns text language sql as $f$
  select coalesce((select string_agg((l ->> 'name') || ' ' || (l ->> 'role'), ', ' order by o)
                     from jsonb_array_elements(e -> 'leaders') with ordinality t(l, o)),
                  case when e ? 'leaders' then 'nobody' else 'no key' end)
    from jsonb_array_elements(pg_temp.page(n) -> 'items') e where e ->> 'session_id' = pg_temp.u(s)::text;
$f$;
select is(pg_temp.led(2, 601), 'Emil teacher', 'a member reads only who agreed to be shown');
select is((pg_temp.page(2) -> 'items' -> 0 ->> 'practitioner_name'), '', 'the lead, who did not agree, is not named either');
select is((select string_agg(distinct e ->> 'practitioner_name', ',') from jsonb_array_elements(pg_temp.page(1) -> 'items') e), 'Dalia',
          'whoever runs the services reads the lead');
select is(pg_temp.led(2, 602), 'Emil teacher', 'a waiting place names them alike');
select is((pg_temp.page(2) -> 'items' -> 0 -> 'leaders'), public.session_leaders_json(pg_temp.u(601), true),
          'the leaders a member reads are those of the class card');
select is(pg_temp.led(1, 602), 'Dalia teacher, Emil teacher, Ada organiser', 'whoever runs the services reads every leader, the lead first');
update public.session_practitioners set public_consent = true where id = pg_temp.u(504);
select is(pg_temp.led(2, 601), 'Emil teacher, Ada organiser', 'somebody who agrees is named from then on');
update public.session_practitioners set public_consent = true where display_name = 'Dalia' and workspace_id = pg_temp.u(101);
select is((pg_temp.page(2) -> 'items' -> 0 ->> 'practitioner_name'), 'Dalia', 'a lead who agrees is named');
update public.session_practitioners set public_consent = false where workspace_id = pg_temp.u(101);
select is(pg_temp.led(2, 601), 'nobody', 'and nobody who takes it back');
select is((pg_temp.page(2) -> 'items' -> 0 ->> 'practitioner_name'), '', 'nor is the lead');

select * from finish();
rollback;
