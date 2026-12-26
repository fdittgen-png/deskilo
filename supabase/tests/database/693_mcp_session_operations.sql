-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3641 (1093): a person's assistant does with sessions what the person may do in the app, for that person only. It
-- lists the sessions with their places, books one (a replay answers the same booking; a full class puts the next person
-- on the waiting list), is refused with the app's reason (not yet open, payment needed), cancels the person's own
-- booking and never another's, and lists the person's own bookings and passes. A connection whose consent does not
-- name the operations is refused each of them; with the sessions off every operation is refused. The app's commands
-- answer as before, and still refuse an assistant's token themselves. Rolled back.
begin;
select plan(27);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-000036413' || lpad(n::text, 3, '0'))::uuid;
$$;
create function pg_temp.act_as(p_user uuid, p_client text default null) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', jsonb_strip_nulls(jsonb_build_object(
    'sub', p_user, 'role', 'authenticated', 'amr', jsonb_build_array(jsonb_build_object('method', 'oauth')),
    'client_id', p_client))::text, true);
end;
$$;
create function pg_temp.call(p_who int, p_op text, p_args jsonb, p_request uuid default null) returns jsonb
language plpgsql as $$
begin
  perform pg_temp.act_as(pg_temp.u(p_who), 'claude-test');
  return public.mcp_execute_v1(public.installation_id(), pg_temp.u(101), p_op,
                               jsonb_build_object('workspace_id', pg_temp.u(101)) || p_args, p_request);
end;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- the owner (1), two members (2, 3) and a member whose consent names none of the operations (4)
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'assistant3641-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 4) n;
insert into auth.identities (id, provider_id, user_id, identity_data, provider, created_at, updated_at)
select gen_random_uuid(), 'google-3641-' || n, pg_temp.u(n), jsonb_build_object('sub', 'google-3641-' || n), 'google', now(), now()
  from generate_series(1, 4) n;
delete from public.identity_authority;
insert into public.identity_authority (kind, issuer) values ('native', 'https://auth.deskilo.test/auth/v1');
insert into public.mcp_clients (client_id, name) values ('claude-test', 'Test assistant') on conflict do nothing;
update public.mcp_runtime set enabled = true;
update public.mcp_limits set calls_per_minute = 1000, mutations_per_minute = 100;

insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags,
                               role_permissions)
values (pg_temp.u(101), 'Studio assistant', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'dev',
        '{"mcpAccess": true, "services": true, "sessions": true, "sessionPasses": true, "invoiceCreditNotes": true, "standaloneInvoicing": true}', '{"member": ["makeReservations"]}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '2026-01-01');

do $$
begin
  for n in 1..4 loop
    perform pg_temp.act_as(pg_temp.u(n));
    perform public.finalize_identity_binding();
  end loop;
end;
$$;
insert into public.mcp_eligibility_grants (installation_id, binding_id, local_user_id, decision_id, decision, status, decided_by, expires_at)
select public.installation_id(), id, local_user_id, gen_random_uuid(), 'approved', 'active', local_user_id, now() + interval '30 days'
  from public.identity_bindings where local_user_id in (select pg_temp.u(n) from generate_series(1, 4) n) and status = 'active';
insert into public.workspace_mcp_policies (workspace_id, installation_id, revision, enabled, operations, target_ceiling)
values (pg_temp.u(101), public.installation_id(), 1, true,
        array['list_sessions', 'book_session', 'cancel_session_booking', 'list_my_session_bookings',
              'list_my_session_holdings', 'list_my_reservations'], 'own');
insert into public.mcp_connections (installation_id, local_user_id, binding_id, client_id)
select public.installation_id(), local_user_id, id, 'claude-test' from public.identity_bindings
 where local_user_id in (select pg_temp.u(n) from generate_series(1, 4) n) and status = 'active';
insert into public.mcp_connection_scopes (connection_id, workspace_id, operations, target_ceiling)
select id, pg_temp.u(101),
       case when local_user_id = pg_temp.u(4) then array['list_my_reservations']
            else array['list_sessions', 'book_session', 'cancel_session_booking', 'list_my_session_bookings',
                       'list_my_session_holdings'] end,
       'own'
  from public.mcp_connections where local_user_id in (select pg_temp.u(n) from generate_series(1, 4) n);

-- a free class of one place in three days (701), a priced class (702), a class in thirty days, not open yet (704)
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 0, 60, 'class', 1, 'on_site'),
  (pg_temp.u(302), pg_temp.u(101), 'Pilates', 1500, 60, 'class', 4, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Studio 1', 'yoga', 12), (pg_temp.u(402), pg_temp.u(101), 'Studio 2', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana'), (pg_temp.u(502), pg_temp.u(101), 'Ben');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301)), (pg_temp.u(101), pg_temp.u(502), pg_temp.u(302));
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state,
                             offered_price_minor, currency)
select pg_temp.u(700 + n), pg_temp.u(101), pg_temp.u(svc), pg_temp.u(pr), pg_temp.u(room),
       date_trunc('hour', now()) + start_after, date_trunc('hour', now()) + start_after + interval '1 hour',
       cap, 'single', 'scheduled', price, case when price is null then null else 'EUR' end
  from (values (1, 301, 501, 401, interval '3 days', 1, null::bigint),
               (2, 302, 502, 402, interval '4 days', 4, 1500::bigint),
               (4, 301, 501, 401, interval '30 days', 1, null::bigint)) v(n, svc, pr, room, start_after, cap, price);
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, quota_period, quota, validity_days,
                                                 category_ids, price_minor, currency) values
  (pg_temp.u(901), pg_temp.u(101), 'session_pass', 'Ten classes', 10, null, null, 180, '{}', 12000, 'EUR');
insert into public.session_entitlements (id, workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                         state, source_kind, granted_by_member_id, grant_reason)
select pg_temp.u(950), pg_temp.u(101), pg_temp.u(202), pg_temp.u(901),
       jsonb_build_object('kind', p.kind, 'name', p.name, 'sessions', p.sessions, 'validity_days', p.validity_days,
                          'category_ids', to_jsonb(p.category_ids)),
       10, public.workspace_today(pg_temp.u(101)) - 1, public.workspace_today(pg_temp.u(101)) + 179, 'active', 'grant',
       pg_temp.u(201), 'welcome'
  from public.session_entitlement_products p where p.id = pg_temp.u(901);

create temp table r (k text primary key, v jsonb);
grant all on r to authenticated;
create function pg_temp.window_args(p_days int) returns jsonb language sql as $$
  select jsonb_build_object('from', now() - interval '1 hour', 'to', now() + make_interval(days => p_days));
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── the sessions and their places ──
insert into r values ('list', pg_temp.call(2, 'list_sessions', pg_temp.window_args(30)));
select is(r.v->>'status', 'completed', 'the assistant lists the sessions') from r where k = 'list';
select is(jsonb_array_length(r.v->'data'->'items'), 3, 'the three scheduled sessions of the window, with their places')
  from r where k = 'list';
select is((select i->>'service' from r, jsonb_array_elements(r.v->'data'->'items') i
            where i->>'session_id' = pg_temp.u(701)::text and r.k = 'list'), 'Yoga', 'each with its service''s name');
select is(pg_temp.call(2, 'list_sessions', pg_temp.window_args(90))->>'status', 'validation_error',
          'a window longer than the reading range is refused');

-- ── booking for oneself ──
insert into r values ('book', pg_temp.call(2, 'book_session', jsonb_build_object('session_id', pg_temp.u(701)), pg_temp.u(601)));
select is(r.v->>'status', 'completed', 'the assistant books the free class') from r where k = 'book';
select is(r.v->'data'->>'state', 'booked', 'the person has the place') from r where k = 'book';
select is((select b.member_id from public.session_bookings b where b.session_id = pg_temp.u(701) and b.state = 'booked'),
          pg_temp.u(202), 'the booking is the calling person''s own');
select is(pg_temp.call(2, 'book_session', jsonb_build_object('session_id', pg_temp.u(701)), pg_temp.u(601))->'data'->>'booking_id',
          (select r.v->'data'->>'booking_id' from r where k = 'book'), 'the same request answers the same booking');
select is(pg_temp.call(3, 'book_session', jsonb_build_object('session_id', pg_temp.u(701)), pg_temp.u(602))->'data'->>'state',
          'waiting', 'the class is full: the next person waits, as in the app');
insert into r values ('early', pg_temp.call(2, 'book_session', jsonb_build_object('session_id', pg_temp.u(704)), pg_temp.u(603)));
select is(r.v->>'status', 'conflict', 'a class not open yet is refused') from r where k = 'early';
select is(r.v->'data'->>'reason', 'not_open', 'with the app''s reason') from r where k = 'early';
select is(pg_temp.call(3, 'book_session', jsonb_build_object('session_id', pg_temp.u(702)), pg_temp.u(604))->>'status',
          'conflict', 'a priced class that nothing the person holds pays for is refused');
select is((select count(*)::int from public.session_bookings b where b.session_id = pg_temp.u(702)), 0,
          'and nothing is booked');

-- ── one's own bookings and passes ──
insert into r values ('mine', pg_temp.call(2, 'list_my_session_bookings', pg_temp.window_args(30)));
select is(jsonb_array_length(r.v->'data'->'items'), 1, 'the person lists their own booking') from r where k = 'mine';
select is(jsonb_array_length(pg_temp.call(3, 'list_my_session_bookings', pg_temp.window_args(30))->'data'->'items'), 1,
          'another person lists only their own (their place on the waiting list)');
insert into r values ('holds', pg_temp.call(2, 'list_my_session_holdings', '{}'));
select is(r.v->'data'->'items'->0->>'product', 'Ten classes', 'the person lists their pass') from r where k = 'holds';
select is(jsonb_array_length(pg_temp.call(3, 'list_my_session_holdings', '{}')->'data'->'items'), 0,
          'another person holds nothing and sees nothing of the first one''s');

-- ── cancelling: one's own, never another's ──
select is(pg_temp.call(3, 'cancel_session_booking',
            jsonb_build_object('booking_id', (select r.v->'data'->>'booking_id' from r where k = 'book')), pg_temp.u(605))
          ->'data'->>'reason', 'unknown', 'another person''s booking is not found');
select is((select b.state from public.session_bookings b where b.id = (select (r.v->'data'->>'booking_id')::uuid from r where k = 'book')),
          'booked', 'and stays booked');
select is(pg_temp.call(2, 'cancel_session_booking',
            jsonb_build_object('booking_id', (select r.v->'data'->>'booking_id' from r where k = 'book')), pg_temp.u(606))
          ->'data'->>'state', 'cancelled', 'the person cancels their own booking');
select isnt((select b.state from public.session_bookings b where b.session_id = pg_temp.u(701) and b.member_id = pg_temp.u(203)),
            'waiting', 'the freed place goes to the person waiting');

-- ── a consent that does not name the operations ──
select is((select array_agg(distinct pg_temp.call(4, op, a, pg_temp.u(610))->>'status')
             from (values ('list_sessions', pg_temp.window_args(30)), ('book_session', jsonb_build_object('session_id', pg_temp.u(701))),
                          ('cancel_session_booking', jsonb_build_object('booking_id', pg_temp.u(999))),
                          ('list_my_session_bookings', pg_temp.window_args(30)), ('list_my_session_holdings', '{}'::jsonb)) o(op, a)),
          array['denied'], 'each operation is refused to a connection whose consent does not name it');

-- ── the app's commands answer as before and still refuse an assistant's token ──
select pg_temp.act_as(pg_temp.u(4));
select is(public.book_session_once(pg_temp.u(101), pg_temp.u(620), pg_temp.u(701), pg_temp.u(204))->>'state', 'waiting',
          'the app books as before');
select is((select count(*)::int from public.session_places_v1(pg_temp.u(101), now() - interval '1 hour', now() + interval '31 days')),
          3, 'the app counts the places as before');
select pg_temp.act_as(pg_temp.u(4), 'claude-test');
select throws_ok(format('select public.book_session_once(%L, %L, %L, %L)', pg_temp.u(101), pg_temp.u(621), pg_temp.u(702), pg_temp.u(204)),
                 'DKO08', null, 'the app''s command still refuses an assistant''s token');
select is((select count(*)::int from public.session_places_v1(pg_temp.u(101), now() - interval '1 hour', now() + interval '31 days')),
          0, 'and so does the app''s count of places');

-- ── the sessions off ──
update public.workspaces set feature_flags = feature_flags || '{"sessions": false}' where id = pg_temp.u(101);
select is(pg_temp.call(2, 'list_sessions', pg_temp.window_args(30))->>'status', 'denied',
          'with the sessions off the assistant is refused');

select * from finish();
rollback;
