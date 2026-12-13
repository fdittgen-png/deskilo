-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3635 (1173): my_sessions_page_v1 offers the person's check-in only where session_check_in_me_v1 takes it -- true
-- while a booked class is under way, false once the class has ended (its attendance still open), false at a business
-- that checks people in at the door only (sessions.self_check_in_minutes 0); and the check-in it does not offer is
-- the one the server refuses. Rolled back.
begin;
select plan(5);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00036353' || lpad(n::text, 4, '0'))::uuid;
$$;
-- person n's can_check_in for one booking, read from their page over the two days around now
create function pg_temp.can(n int, p_booking uuid) returns text language plpgsql as $f$
declare v jsonb;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  v := public.my_sessions_page_v1(now() - interval '1 day', now() + interval '1 day');
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return (select e ->> 'can_check_in' from jsonb_array_elements(v -> 'items') e where e ->> 'id' = p_booking::text);
end $f$;
-- as person n: the statement's text, or the refusal's state and reason
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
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
grant execute on all functions in schema pg_temp to authenticated;

-- 1 the studio's owner, 2 Bruno (a member of both studios), 3 the door-only studio's owner
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'window3635-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Studio Window', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"services": true, "sessions": true}'),
  (pg_temp.u(102), 'Studio Door', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(3), '{"services": true, "sessions": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(102), pg_temp.u(3), true, true, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(102), pg_temp.u(2), false, false, 'active', '2026-01-01');
-- the second studio checks people in at the door only
insert into public.setting_values (scope, workspace_id, key, value)
values ('workspace', pg_temp.u(102), 'sessions.self_check_in_minutes', '0'::jsonb);
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 0, 60, 'class', 8, 'online'),
  (pg_temp.u(302), pg_temp.u(102), 'Barre', 0, 60, 'class', 8, 'online');
insert into public.session_practitioners (id, workspace_id, display_name) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana'), (pg_temp.u(502), pg_temp.u(102), 'Eva');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301)), (pg_temp.u(102), pg_temp.u(502), pg_temp.u(302));
-- 601 under way; 602 ended ten minutes ago (its attendance still open); 603 under way at the door-only studio
insert into public.sessions (id, workspace_id, service_id, practitioner_id, starts_at, ends_at, capacity, origin, state) values
  (pg_temp.u(601), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), now() - interval '5 minutes', now() + interval '55 minutes', 8, 'single', 'scheduled'),
  (pg_temp.u(602), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), now() - interval '70 minutes', now() - interval '10 minutes', 8, 'single', 'scheduled'),
  (pg_temp.u(603), pg_temp.u(102), pg_temp.u(302), pg_temp.u(502), now() - interval '5 minutes', now() + interval '55 minutes', 8, 'single', 'scheduled');
insert into public.session_bookings (id, workspace_id, session_id, member_id, state) values
  (pg_temp.u(701), pg_temp.u(101), pg_temp.u(601), pg_temp.u(202), 'booked'),
  (pg_temp.u(702), pg_temp.u(101), pg_temp.u(602), pg_temp.u(202), 'booked'),
  (pg_temp.u(703), pg_temp.u(102), pg_temp.u(603), pg_temp.u(204), 'booked');

select is(pg_temp.can(2, pg_temp.u(701)), 'true', 'a booked class under way offers its check-in');
select is(pg_temp.can(2, pg_temp.u(702)), 'false', 'a class that has ended offers none, while its attendance is still open');
select is(pg_temp.can(2, pg_temp.u(703)), 'false', 'a business that checks people in at the door only offers none');
select is(pg_temp.run_as(2, format('select public.session_check_in_me_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(901), pg_temp.u(702))),
          'ERR DKO14 closed', 'the check-in it does not offer after the end is the one the server refuses');
select is(pg_temp.run_as(2, format('select public.session_check_in_me_v1(%L, %L, %L)::text', pg_temp.u(102), pg_temp.u(902), pg_temp.u(703))),
          'ERR DKO14 not_from_me', 'and so is the one at the door-only studio');

select * from finish();
rollback;
