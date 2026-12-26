-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5256 (1228): a person's assistant does with the day, the roster and the clients what the person may do in the app,
-- through the same cores. The owner lists the day's sessions and reads a roster, without a person's name unless it is
-- disclosed; checks a person in, marks one as not come and adds a walk-in, each acting once for a request id sent again;
-- a practitioner holding bookOwnAppointments finds a client of theirs and books an appointment for one with themself,
-- never with another practitioner; a new client is made only after the person confirmed it in the app, once, and only
-- by whoever the app lets make one (not by a holder of bookOwnAppointments with no practitioner linked). Without
-- viewRoster, checkInSessions or a booking right the operation is refused; a connection whose consent does not name it
-- is refused it; with the sessions off nothing is exposed. The answers follow the workspace's disclosure settings: a
-- name it does not disclose is neither shown nor searched on. Rolled back.
begin;
select plan(43);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00052560' || lpad(n::text, 4, '0'))::uuid;
$$;
-- the day of the appointments: three days from now, on the business's calendar
create function pg_temp.d() returns date language sql stable as $$
  select (now() at time zone 'Europe/Paris')::date + 3
$$;
create function pg_temp.at(p_hh text) returns timestamptz language sql stable as $$
  select (pg_temp.d() + p_hh::time) at time zone 'Europe/Paris'
$$;
create function pg_temp.act_as(p_user uuid, p_client text default null) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', jsonb_strip_nulls(jsonb_build_object(
    'sub', p_user, 'role', 'authenticated', 'amr', jsonb_build_array(jsonb_build_object('method', 'oauth')),
    'client_id', p_client))::text, true);
end;
$$;
create function pg_temp.call(p_who int, p_op text, p_args jsonb, p_request int default null) returns jsonb
language plpgsql as $$
begin
  perform pg_temp.act_as(pg_temp.u(p_who), 'claude-test');
  return public.mcp_execute_v1(public.installation_id(), pg_temp.u(101), p_op,
                               jsonb_build_object('workspace_id', pg_temp.u(101)) || p_args,
                               case when p_request is null then null else pg_temp.u(p_request) end);
end;
$$;
-- status:code of an answer
create function pg_temp.got(p jsonb) returns text language sql immutable as $$
  select (p ->> 'status') || ':' || coalesce(p -> 'data' ->> 'reason', p -> 'error' ->> 'code', '')
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- 1 the owner; 2 Ana, a practitioner; 3 Dora and 4 Max, members; Max's consent names none of the operations. Every
-- member holds bookOwnAppointments through the member role: only a linked practitioner books with it.
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'roster5256-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 4) n;
insert into auth.identities (id, provider_id, user_id, identity_data, provider, created_at, updated_at)
select gen_random_uuid(), 'google-5256-' || n, pg_temp.u(n), jsonb_build_object('sub', 'google-5256-' || n), 'google',
       now(), now()
  from generate_series(1, 4) n;
delete from public.identity_authority;
insert into public.identity_authority (kind, issuer) values ('native', 'https://auth.deskilo.test/auth/v1');
insert into public.mcp_clients (client_id, name) values ('claude-test', 'Test assistant') on conflict do nothing;
update public.mcp_runtime set enabled = true;
update public.mcp_disclosure_maximum set optional_fields = '{}';
update public.mcp_limits set calls_per_minute = 1000, mutations_per_minute = 100;

insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags,
                               role_permissions)
values (pg_temp.u(101), 'Studio Appel', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'dev',
        '{"mcpAccess": true, "services": true, "sessions": true, "sessionAppointments": true}',
        '{"member": ["makeReservations", "bookOwnAppointments"]}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at, managed_name) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01', ''),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01', ''),
  (pg_temp.u(203), pg_temp.u(101), null, false, false, 'active', '2026-01-01', 'Clara Petit'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01', ''),
  (pg_temp.u(205), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '2026-01-01', '');

do $$
begin
  for n in 1..4 loop
    perform pg_temp.act_as(pg_temp.u(n));
    perform public.finalize_identity_binding();
  end loop;
end;
$$;
insert into public.mcp_eligibility_grants (installation_id, binding_id, local_user_id, decision_id, decision, status,
                                           decided_by, expires_at)
select public.installation_id(), id, local_user_id, gen_random_uuid(), 'approved', 'active', local_user_id,
       now() + make_interval(days => 30)
  from public.identity_bindings where local_user_id in (select pg_temp.u(n) from generate_series(1, 4) n)
   and status = 'active';
insert into public.workspace_mcp_policies (workspace_id, installation_id, revision, enabled, operations, target_ceiling)
values (pg_temp.u(101), public.installation_id(), 1, true,
        array['list_roster_sessions', 'get_session_roster', 'check_in_participant', 'mark_not_come', 'add_walk_in',
              'find_clients', 'book_appointment_for_client', 'create_client', 'list_my_reservations'], 'workspace');
insert into public.mcp_connections (installation_id, local_user_id, binding_id, client_id)
select public.installation_id(), local_user_id, id, 'claude-test' from public.identity_bindings
 where local_user_id in (select pg_temp.u(n) from generate_series(1, 4) n) and status = 'active';
insert into public.mcp_connection_scopes (connection_id, workspace_id, operations, target_ceiling)
select id, pg_temp.u(101),
       case when local_user_id = pg_temp.u(4) then array['list_my_reservations']
            else array['list_roster_sessions', 'get_session_roster', 'check_in_participant', 'mark_not_come',
                       'add_walk_in', 'find_clients', 'book_appointment_for_client', 'create_client'] end,
       'workspace'
  from public.mcp_connections where local_user_id in (select pg_temp.u(n) from generate_series(1, 4) n);

-- the setup below is written as the system, not as one of the people bound above
do $$
begin
  perform set_config('request.jwt.claims', '', true);
end;
$$;
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, room_kind,
                             delivery, session_step_minutes) values
  (pg_temp.u(301), pg_temp.u(101), 'Massage', 0, 60, 'appointment', 1, 'treatment', 'on_site', 60),
  (pg_temp.u(302), pg_temp.u(101), 'Yoga', 0, 60, 'class', 2, null, 'on_site', null);
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Cabin 1', 'treatment', 1), (pg_temp.u(402), pg_temp.u(101), 'Hall', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana', pg_temp.u(202)), (pg_temp.u(502), pg_temp.u(101), 'Eva', null);
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301)), (pg_temp.u(101), pg_temp.u(502), pg_temp.u(301)),
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(302));
insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, on_date, starts, ends, available)
select pg_temp.u(101), pg_temp.u(p), extract(isodow from pg_temp.d())::int, null, '09:00'::time, '12:00'::time, true
  from unnest(array[501, 502]) p;
-- Ana's class running now (started ten minutes ago), one in three hours, one a week ago Clara came to
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin,
                             state)
values
  (pg_temp.u(701), pg_temp.u(101), pg_temp.u(302), pg_temp.u(501), pg_temp.u(402),
   date_trunc('minute', now()) - make_interval(mins => 10), date_trunc('minute', now()) + make_interval(mins => 50), 2,
   'single', 'scheduled'),
  (pg_temp.u(702), pg_temp.u(101), pg_temp.u(302), pg_temp.u(501), pg_temp.u(402),
   date_trunc('minute', now()) + make_interval(hours => 3), date_trunc('minute', now()) + make_interval(hours => 4), 2,
   'single', 'scheduled'),
  (pg_temp.u(703), pg_temp.u(101), pg_temp.u(302), pg_temp.u(501), pg_temp.u(402),
   date_trunc('minute', now()) - make_interval(days => 7),
   date_trunc('minute', now()) - make_interval(days => 7) + make_interval(hours => 1), 2, 'single', 'completed');
insert into public.session_bookings (id, workspace_id, session_id, member_id, state) values
  (pg_temp.u(801), pg_temp.u(101), pg_temp.u(703), pg_temp.u(203), 'attended'),
  (pg_temp.u(802), pg_temp.u(101), pg_temp.u(701), pg_temp.u(204), 'booked');

create temp table r (k text primary key, v jsonb);
grant all on r to authenticated;
create function pg_temp.span(p_from_hours int, p_to_hours int) returns jsonb language sql stable as $$
  select jsonb_build_object('from', now() + make_interval(hours => p_from_hours),
                            'to', now() + make_interval(hours => p_to_hours))
$$;
create function pg_temp.appointment(p_practitioner int, p_hh text, p_member int) returns jsonb language sql stable as $$
  select jsonb_build_object('service_id', pg_temp.u(301), 'practitioner_id', pg_temp.u(p_practitioner),
                            'starts_at', pg_temp.at(p_hh),
                            'member_id', pg_temp.u(p_member))
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── the day and the roster ──
insert into r values ('day', pg_temp.call(1, 'list_roster_sessions', pg_temp.span(-1, 5) || '{"mine": false}'));
select is(format('%s %s', pg_temp.got(r.v), jsonb_array_length(r.v -> 'data' -> 'items')), 'completed: 2',
          'the owner lists the day''s two sessions') from r where k = 'day';
select is(format('%s %s %s', r.v -> 'data' -> 'items' -> 0 ->> 'room', r.v -> 'data' -> 'items' -> 0 ->> 'booked',
                 (r.v -> 'data' -> 'items' -> 0 ? 'practitioner')::text), 'Hall 1 false',
          'each with its room and its places booked, and no practitioner''s name') from r where k = 'day';
select is(jsonb_array_length(pg_temp.call(1, 'list_roster_sessions', pg_temp.span(-1, 5)) -> 'data' -> 'items'), 0,
          'by default the person''s own sessions only: the owner gives none');
select is(pg_temp.got(pg_temp.call(1, 'list_roster_sessions', pg_temp.span(-1, 24 * 15))), 'conflict:span',
          'a span longer than fourteen days is refused by name');
select is(pg_temp.got(pg_temp.call(2, 'list_roster_sessions', pg_temp.span(-1, 5))), 'denied:forbidden',
          'without viewRoster the day is refused');
insert into r values ('roster', pg_temp.call(1, 'get_session_roster', jsonb_build_object('session_id', pg_temp.u(701))));
select is(format('%s %s %s', pg_temp.got(r.v), r.v -> 'data' -> 'places' -> 0 ->> 'booking_id',
                 r.v -> 'data' -> 'places' -> 0 ->> 'state'), format('completed: %s booked', pg_temp.u(802)),
          'the owner reads the roster: Dora''s place, booked') from r where k = 'roster';
select is((select string_agg(k, ',' order by k) from jsonb_object_keys(r.v -> 'data' -> 'places' -> 0) k),
          'booking_id,member_id,state', 'without the person''s name, which nobody disclosed') from r where k = 'roster';
select is(pg_temp.got(pg_temp.call(1, 'get_session_roster', jsonb_build_object('session_id', pg_temp.u(799)))),
          'conflict:unknown', 'an unknown session is refused by name');
select is(pg_temp.got(pg_temp.call(2, 'get_session_roster', jsonb_build_object('session_id', pg_temp.u(701)))),
          'denied:forbidden', 'without viewRoster the roster is refused');
select is(pg_temp.got(pg_temp.call(4, 'get_session_roster', jsonb_build_object('session_id', pg_temp.u(701)))),
          'denied:no_consent', 'a connection whose consent does not name the operation is refused it');

-- ── at the door ──
insert into r values ('in', pg_temp.call(1, 'check_in_participant', jsonb_build_object('booking_id', pg_temp.u(802)), 901));
select is(format('%s %s', pg_temp.got(r.v), r.v -> 'data' ->> 'state'), 'completed: attended',
          'the owner checks Dora in') from r where k = 'in';
select is(pg_temp.call(1, 'check_in_participant', jsonb_build_object('booking_id', pg_temp.u(802)), 901) -> 'data'
            ->> 'checked_in_at', (select r.v -> 'data' ->> 'checked_in_at' from r where k = 'in'),
          'the same request answers the same check-in');
select is((select format('%s %s', state, checked_in_via) from public.session_bookings where id = pg_temp.u(802)),
          'attended roster', 'checked in once, from the roster');
select is(pg_temp.got(pg_temp.call(2, 'check_in_participant', jsonb_build_object('booking_id', pg_temp.u(802)), 902)),
          'denied:forbidden', 'without checkInSessions nobody is checked in');
insert into r values ('out', pg_temp.call(1, 'mark_not_come', jsonb_build_object('booking_id', pg_temp.u(802)), 903));
select is(format('%s %s', pg_temp.got(r.v), r.v -> 'data' ->> 'state'), 'completed: no_show',
          'the owner marks Dora as not come') from r where k = 'out';
select is(pg_temp.got(pg_temp.call(1, 'mark_not_come', jsonb_build_object('booking_id', pg_temp.u(802)), 903)),
          'completed:', 'the same request answers once more');
select is(pg_temp.got(pg_temp.call(2, 'mark_not_come', jsonb_build_object('booking_id', pg_temp.u(802)), 904)),
          'denied:forbidden', 'without checkInSessions nobody is marked');
insert into r values ('walk', pg_temp.call(1, 'add_walk_in', jsonb_build_object('session_id', pg_temp.u(701),
                                                                                 'member_id', pg_temp.u(203)), 905));
select is(format('%s %s %s', pg_temp.got(r.v), r.v -> 'data' ->> 'state', r.v -> 'data' ->> 'member_id'),
          format('completed: attended %s', pg_temp.u(203)), 'Clara walks in: booked and checked in') from r where k = 'walk';
select is(pg_temp.call(1, 'add_walk_in', jsonb_build_object('session_id', pg_temp.u(701), 'member_id', pg_temp.u(203)),
                       905) -> 'data' ->> 'booking_id', (select r.v -> 'data' ->> 'booking_id' from r where k = 'walk'),
          'the same request answers the same place');
select is((select count(*)::int from public.session_bookings where session_id = pg_temp.u(701)
            and member_id = pg_temp.u(203)), 1, 'booked once');
select is(pg_temp.got(pg_temp.call(1, 'add_walk_in', jsonb_build_object('session_id', pg_temp.u(702),
                                                                          'member_id', pg_temp.u(205)), 906)),
          'conflict:too_early', 'three hours before the start is too early, by name');
select is(pg_temp.got(pg_temp.call(2, 'add_walk_in', jsonb_build_object('session_id', pg_temp.u(701),
                                                                          'member_id', pg_temp.u(205)), 907)),
          'denied:forbidden', 'without checkInSessions nobody walks in');

-- ── the practitioner's clients ──
select is(jsonb_array_length(pg_temp.call(2, 'find_clients', '{"name": "cla"}') -> 'data' -> 'items'), 0,
          'a name the workspace does not disclose to the assistant finds nobody');
update public.mcp_disclosure_maximum set optional_fields = array['name'];
update public.workspace_mcp_policies set optional_fields = array['name'] where workspace_id = pg_temp.u(101);
update public.mcp_connection_scopes set optional_fields = array['name'] where workspace_id = pg_temp.u(101);
insert into r values ('find', pg_temp.call(2, 'find_clients', '{"name": "cla"}'));
select is(format('%s %s', pg_temp.got(r.v), r.v -> 'data' -> 'items' -> 0 ->> 'member_id'),
          format('completed: %s', pg_temp.u(203)), 'disclosed, Ana finds Clara, her client') from r where k = 'find';
select is(r.v -> 'data' -> 'items' -> 0 ->> 'name', 'Clara Petit', 'and her name, as disclosed') from r where k = 'find';
-- two customers added for an invoice, one of them archived, and a member of the same name who never came to Ana
insert into public.members (id, workspace_id, user_id, status, managed_name) values
  (pg_temp.u(213), pg_temp.u(101), null, 'active', 'Mona Rocher');
insert into public.members (id, workspace_id, user_id, status, origin, subscription_pct, overage_policy)
select pg_temp.u(n), pg_temp.u(101), null, 'customer', 'delegated', 0, 'blocked' from generate_series(211, 212) n;
insert into public.billing_parties (member_id, workspace_id, first_name, last_name, archived_at) values
  (pg_temp.u(211), pg_temp.u(101), 'Nadia', 'Rocher', null), (pg_temp.u(212), pg_temp.u(101), 'Alix', 'Rocher', now());
insert into r values ('customers', pg_temp.call(1, 'find_clients', '{"name": "rocher"}'));
select is((select string_agg(c ->> 'name', ', ') from jsonb_array_elements(r.v -> 'data' -> 'items') c), 'Mona Rocher, Nadia Rocher',
          'the owner''s assistant finds the member and the customer of the invoices, and not the archived one') from r where k = 'customers';
select is(jsonb_array_length(pg_temp.call(2, 'find_clients', '{"name": "rocher"}') -> 'data' -> 'items'), 0,
          'Ana''s finds none of them: they never came to her');
update public.workspaces set role_permissions = '{"member": ["makeReservations", "bookOwnAppointments", "viewDirectory"]}' where id = pg_temp.u(101);
insert into r values ('directory', pg_temp.call(2, 'find_clients', '{"name": "rocher"}'));
update public.workspaces set role_permissions = '{"member": ["makeReservations", "bookOwnAppointments"]}' where id = pg_temp.u(101);
select is((select string_agg(c ->> 'name', ', ') from jsonb_array_elements(r.v -> 'data' -> 'items') c), 'Mona Rocher',
          'with the right to see the directory it finds the member, and still not the customer') from r where k = 'directory';
update public.mcp_disclosure_maximum set optional_fields = '{}';
update public.workspace_mcp_policies set optional_fields = '{}' where workspace_id = pg_temp.u(101);
update public.mcp_connection_scopes set optional_fields = '{}' where workspace_id = pg_temp.u(101);
insert into r values ('book', pg_temp.call(2, 'book_appointment_for_client', pg_temp.appointment(501, '09:00', 203), 908));
select is(format('%s %s', pg_temp.got(r.v), r.v -> 'data' ->> 'member_id'), format('completed: %s', pg_temp.u(203)),
          'Ana books Clara with herself') from r where k = 'book';
select is(pg_temp.call(2, 'book_appointment_for_client', pg_temp.appointment(501, '09:00', 203), 908) -> 'data'
            ->> 'booking_id', (select r.v -> 'data' ->> 'booking_id' from r where k = 'book'),
          'the same request answers the same booking');
select is((select count(*)::int from public.sessions where workspace_id = pg_temp.u(101) and origin = 'appointment'), 1,
          'one appointment');
select is(pg_temp.got(pg_temp.call(2, 'book_appointment_for_client', pg_temp.appointment(502, '10:00', 203), 909)),
          'conflict:own_only', 'Ana books no appointment with Eva');
insert into r values ('new', pg_temp.call(2, 'create_client', '{"first_name": "Zoé", "last_name": "Neuve"}', 910));
select is(pg_temp.got(r.v), 'requires_confirmation:', 'a new client waits for Ana''s confirmation') from r where k = 'new';
select is((select count(*)::int from public.members where workspace_id = pg_temp.u(101) and origin = 'guest'), 0,
          'and nothing is made before it');
select is(pg_temp.got(pg_temp.call(2, 'create_client', '{"first_name": " ", "last_name": ""}', 911)),
          'validation_error:invalid_arguments', 'a client without a name is refused before anyone is asked');
do $$
begin
  perform pg_temp.act_as(pg_temp.u(2));
  perform public.mcp_confirm_action(
    (select (r.v -> 'data' ->> 'confirmation_id')::uuid from r where k = 'new'), true);
end;
$$;
insert into r values ('made', pg_temp.call(2, 'create_client', '{"first_name": "Zoé", "last_name": "Neuve"}', 910));
select is(format('%s %s', pg_temp.got(r.v), r.v -> 'data' ->> 'created'), 'completed: true',
          'confirmed in the app, the same request makes the client') from r where k = 'made';
select is(pg_temp.call(2, 'create_client', '{"first_name": "Zoé", "last_name": "Neuve"}', 910) -> 'data' ->> 'member_id',
          (select r.v -> 'data' ->> 'member_id' from r where k = 'made'), 'sent again, the same answer');
select is((select format('%s %s %s', count(*), min(m.managed_name), bool_and(m.user_id is null)::text) from public.members m
            where m.workspace_id = pg_temp.u(101) and m.origin = 'guest'), '1 Zoé NEUVE true',
          'one accountless client record, made once');
insert into r values ('dora', pg_temp.call(3, 'create_client', '{"first_name": "Yann"}', 913));
do $$
begin
  perform pg_temp.act_as(pg_temp.u(3));
  perform public.mcp_confirm_action(
    (select (r.v -> 'data' ->> 'confirmation_id')::uuid from r where k = 'dora'), true);
end;
$$;
select is(pg_temp.got(pg_temp.call(3, 'create_client', '{"first_name": "Yann"}', 913)), 'denied:forbidden',
          'booking her own appointments with no practitioner linked to her, Dora makes no client, as in the app');
select is((select count(*)::int from public.members where workspace_id = pg_temp.u(101) and origin = 'guest'), 1,
          'and nothing more is made');

-- ── without the booking rights, or with the sessions off ──
update public.workspaces set role_permissions = '{"member": ["makeReservations"]}' where id = pg_temp.u(101);
select is(pg_temp.got(pg_temp.call(3, 'find_clients', '{"name": "cla"}')), 'denied:forbidden',
          'without a booking right nobody finds a client');
select is(pg_temp.got(pg_temp.call(2, 'book_appointment_for_client', pg_temp.appointment(501, '11:00', 203), 912)),
          'denied:forbidden', 'nor books one an appointment');
update public.workspaces set feature_flags = feature_flags || '{"sessions": false}' where id = pg_temp.u(101);
select is(pg_temp.got(pg_temp.call(1, 'get_session_roster', jsonb_build_object('session_id', pg_temp.u(701)))),
          'denied:not_exposed', 'with the sessions off the roster is not exposed');

select * from finish();
rollback;
