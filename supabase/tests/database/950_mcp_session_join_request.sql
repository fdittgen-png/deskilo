-- SPDX-License-Identifier: AGPL-3.0-or-later
-- An assistant and the requests to join a class (1262): it sends the connected person's request once (a replay answers
-- the same request), with the refusals of the app, and withdraws it while it waits; the person's own path is unchanged,
-- and each side meets the request the other sent. An assistant never accepts or declines, never acts for a person it is
-- not bound to, and neither reaches the app's commands with its token nor the cores beneath them. Rolled back.
begin;
select plan(42);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-000095013' || lpad(n::text, 3, '0'))::uuid;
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
       'assistant9500-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 4) n;
insert into auth.identities (id, provider_id, user_id, identity_data, provider, created_at, updated_at)
select gen_random_uuid(), 'google-9500-' || n, pg_temp.u(n), jsonb_build_object('sub', 'google-9500-' || n), 'google', now(), now()
  from generate_series(1, 4) n;
delete from public.identity_authority;
insert into public.identity_authority (kind, issuer) values ('native', 'https://auth.deskilo.test/auth/v1');
insert into public.mcp_clients (client_id, name) values ('claude-test', 'Test assistant') on conflict do nothing;
update public.mcp_runtime set enabled = true;
update public.mcp_limits set calls_per_minute = 1000, mutations_per_minute = 100;

insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags,
                               role_permissions)
values (pg_temp.u(101), 'Studio requests by assistant', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'dev',
        '{"mcpAccess": true, "services": true, "sessions": true, "sessionRequests": true}', '{"member": ["makeReservations"]}');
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
        array['book_session', 'request_to_join_session', 'withdraw_join_request', 'list_my_reservations'], 'own');
insert into public.mcp_connections (installation_id, local_user_id, binding_id, client_id)
select public.installation_id(), local_user_id, id, 'claude-test' from public.identity_bindings
 where local_user_id in (select pg_temp.u(n) from generate_series(1, 4) n) and status = 'active';
insert into public.mcp_connection_scopes (connection_id, workspace_id, operations, target_ceiling)
select id, pg_temp.u(101),
       case when local_user_id = pg_temp.u(4) then array['list_my_reservations']
            else array['book_session', 'request_to_join_session', 'withdraw_join_request'] end,
       'own'
  from public.mcp_connections where local_user_id in (select pg_temp.u(n) from generate_series(1, 4) n);

-- Yoga takes requests, Pilates is booked directly; 701, 702 and 703 are Yoga in three, four and five days, 704 is Pilates,
-- 705 is Yoga in ten hours, after its requests closed
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery,
                             session_join) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 0, 60, 'class', 6, 'on_site', 'request'),
  (pg_temp.u(302), pg_temp.u(101), 'Pilates', 0, 60, 'class', 6, 'on_site', null);
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Studio 1', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values (pg_temp.u(501), pg_temp.u(101), 'Ana');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301)), (pg_temp.u(101), pg_temp.u(501), pg_temp.u(302));
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state)
select pg_temp.u(700 + n), pg_temp.u(101), pg_temp.u(svc), pg_temp.u(501), pg_temp.u(401),
       date_trunc('hour', now()) + start_after, date_trunc('hour', now()) + start_after + interval '1 hour', 6, 'single', 'scheduled'
  from (values (1, 301, interval '3 days'), (2, 301, interval '4 days'), (3, 301, interval '5 days'),
               (4, 302, interval '6 days'), (5, 301, interval '10 hours')) v(n, svc, start_after);

create temp table r (k text primary key, v jsonb);
-- the assistant of person [p_who] sends or withdraws the request for a class
create function pg_temp.send(p_who int, p_req int, p_session int, p_more jsonb default '{}') returns jsonb language sql as $$
  select pg_temp.call(p_who, 'request_to_join_session', jsonb_build_object('session_id', pg_temp.u(p_session)) || p_more, pg_temp.u(p_req));
$$;
create function pg_temp.withdraw(p_who int, p_req int, p_session int, p_more jsonb default '{}') returns jsonb language sql as $$
  select pg_temp.call(p_who, 'withdraw_join_request', jsonb_build_object('session_id', pg_temp.u(p_session)) || p_more, pg_temp.u(p_req));
$$;
-- an app command as person [p_who], through [p_client] (null: the app itself); its answer, or the refusal's code and reason
create function pg_temp.app(p_who int, p_sql text, p_client text default null) returns jsonb language plpgsql as $$
declare v jsonb; d text;
begin
  perform pg_temp.act_as(pg_temp.u(p_who), p_client);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := jsonb_build_object('refused', sqlstate, 'reason', case when d like '{%' then d::jsonb ->> 'reason' end);
  end;
  execute 'reset role';
  return v;
end;
$$;
create function pg_temp.app_send(p_who int, p_req int, p_session int, p_member int, p_client text default null)
returns jsonb language sql as $$
  select pg_temp.app(p_who, format('select public.session_join_request_send_v1(%L, %L, %L, null, %L, null)',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.u(p_session), pg_temp.u(p_member)), p_client);
$$;
create function pg_temp.app_decide(p_who int, p_req int, p_join uuid, p_accept boolean, p_client text default null)
returns jsonb language sql as $$
  select pg_temp.app(p_who, format('select public.session_join_request_decide_v1(%L, %L, %L, %L, null)',
    pg_temp.u(101), pg_temp.u(p_req), p_join, p_accept), p_client);
$$;
-- the latest request of a member for a class
create function pg_temp.jr(p_member int, p_session int) returns uuid language sql as $$
  select id from public.session_join_requests where member_id = pg_temp.u(p_member) and session_id = pg_temp.u(p_session)
   order by state = 'requested' desc, created_datetime desc, id limit 1;
$$;
-- how many requests a member has for a class, by state
create function pg_temp.states(p_member int, p_session int) returns text language sql as $$
  select string_agg(state, ',' order by state) from public.session_join_requests
   where member_id = pg_temp.u(p_member) and session_id = pg_temp.u(p_session);
$$;

-- ── sending ──
select is(pg_temp.call(2, 'book_session', jsonb_build_object('session_id', pg_temp.u(701)), pg_temp.u(601)) #>> '{data,reason}',
          'request_needed', 'a class joined on request is not booked by the assistant either, and the reason says so');
insert into r values ('send', pg_temp.send(2, 602, 701, '{"message": "First time, a bad knee"}'));
select is((select v ->> 'status' || ':' || (v #>> '{data,state}') from r where k = 'send'), 'completed:requested',
          'the assistant sends the request, with no confirmation asked');
select is((select member_id::text || ':' || requested_by || ':' || message from public.session_join_requests
            where id = (select (v #>> '{data,join_request_id}')::uuid from r where k = 'send')),
          pg_temp.u(202)::text || ':' || pg_temp.u(202)::text || ':First time, a bad knee', 'it is the connected person''s own request, with their words');
select is(pg_temp.send(2, 602, 701, '{"message": "First time, a bad knee"}') #>> '{data,join_request_id}',
          (select v #>> '{data,join_request_id}' from r where k = 'send'), 'the same request id answers the same request');
select is(pg_temp.states(202, 701), 'requested', 'and nothing is sent twice');
select is(pg_temp.send(2, 602, 702) #>> '{error,code}', 'request_id_reused', 'the same request id for another class is refused');
select is(pg_temp.send(2, 602, 701, '{"message": "Another text"}') #>> '{error,code}', 'request_id_reused', 'and with another message');
select is(pg_temp.send(2, 603, 701) #>> '{data,reason}', 'request_waiting', 'a second request is refused while the first waits');
select is(pg_temp.send(2, 604, 704) #>> '{data,reason}', 'request_direct', 'a class booked directly takes no request');
select is((select (a #>> '{data,reason}') || ':' || (a #>> '{data,hours}') from pg_temp.send(2, 605, 705) a), 'requests_closed:24',
          'requests are closed 24 hours before the start for it too, and it says so');
select is(pg_temp.send(2, 606, 702, jsonb_build_object('message', repeat('x', 281))) #>> '{data,reason}', 'message_too_long',
          'a message longer than the business allows is refused');

-- ── for the connected person only ──
select is(pg_temp.send(2, 607, 702, jsonb_build_object('member_id', pg_temp.u(203))) #>> '{data,reason}', 'not_allowed',
          'an assistant naming a person it is not bound to is refused');
select is(pg_temp.send(1, 608, 702, jsonb_build_object('member_id', pg_temp.u(203))) #>> '{data,reason}', 'not_allowed',
          'also where the connected person books for anyone in the app');
select is((select count(*)::int from public.session_join_requests where session_id = pg_temp.u(702)), 0, 'and no request is made, for either person');
select is(pg_temp.withdraw(3, 609, 701) #>> '{data,reason}', 'unknown', 'another person''s request is not found');
select is(pg_temp.withdraw(1, 610, 701, jsonb_build_object('member_id', pg_temp.u(202))) #>> '{data,reason}', 'unknown',
          'nor withdrawn by naming the person');
select is(pg_temp.states(202, 701), 'requested', 'and it keeps waiting');
select is(pg_temp.send(4, 611, 702) ->> 'status' || ':' || (pg_temp.withdraw(4, 612, 702) ->> 'status'), 'denied:denied',
          'a connection whose consent names neither operation is refused both');

-- ── an assistant never decides ──
select is(pg_temp.call(1, 'session_join_request_decide', jsonb_build_object('join_request_id', pg_temp.jr(202, 701), 'accept', true),
                       pg_temp.u(613)) #>> '{error,code}', 'unknown_operation', 'no operation decides a request');
select is(pg_temp.app_decide(1, 614, pg_temp.jr(202, 701), true, 'claude-test') ->> 'reason', 'not_allowed',
          'the app''s command refuses an assistant accepting, even for the owner');
select is(pg_temp.app_decide(1, 615, pg_temp.jr(202, 701), false, 'claude-test') ->> 'reason', 'not_allowed', 'and declining');
select is(pg_temp.states(202, 701), 'requested', 'and the request keeps waiting, undecided');

-- ── the app's commands and the cores stay closed to an assistant's token ──
select is(pg_temp.app_send(2, 616, 702, 202, 'claude-test') ->> 'reason', 'not_allowed',
          'the app''s command to send still refuses an assistant''s token');
select is(pg_temp.app(2, format('select public.session_join_request_withdraw_v1(%L, %L, %L)', pg_temp.u(101), pg_temp.u(617),
                                pg_temp.jr(202, 701)), 'claude-test') ->> 'reason', 'unknown', 'and so does the one to withdraw');
select ok(not has_function_privilege('authenticated', 'public.session_join_request_send_core(uuid,uuid,uuid,uuid,uuid,text)', 'execute')
      and not has_function_privilege('authenticated', 'public.session_join_request_withdraw_core(uuid,uuid,uuid,uuid)', 'execute'),
          'nobody signed in calls the cores, which check no caller');

-- ── withdrawing ──
insert into r values ('withdraw', pg_temp.withdraw(2, 620, 701));
select is((select v #>> '{data,state}' from r where k = 'withdraw'), 'withdrawn', 'the assistant withdraws the waiting request');
select is(pg_temp.withdraw(2, 620, 701) #>> '{data,join_request_id}', (select v #>> '{data,join_request_id}' from r where k = 'send'),
          'the same request id answers the same withdrawal');
select is(pg_temp.withdraw(2, 621, 701) #>> '{data,reason}', 'request_decided', 'a request already withdrawn is not withdrawn again');

-- ── the person's own path is unchanged, and both sides meet the same requests ──
select is(pg_temp.app_send(3, 630, 702, 203) ->> 'state', 'requested', 'the app sends a person''s own request as before');
select is(pg_temp.app_send(3, 630, 702, 203) ->> 'replayed', 'true', 'and answers its request id again');
select is(pg_temp.app_send(3, 631, 702, 202) ->> 'reason', 'not_allowed', 'a customer still sends none for another');
select is(pg_temp.withdraw(3, 632, 702) #>> '{data,state}', 'withdrawn', 'the assistant withdraws a request the person sent in the app');
select is(pg_temp.send(3, 633, 703) #>> '{data,state}', 'requested', 'the assistant sends one for another class');
select is(pg_temp.app(3, format('select public.session_join_request_withdraw_v1(%L, %L, %L)', pg_temp.u(101), pg_temp.u(634),
                                pg_temp.jr(203, 703))) ->> 'state', 'withdrawn', 'which the person withdraws in the app');
select is(pg_temp.send(2, 635, 703) #>> '{data,state}', 'requested', 'a request sent by an assistant');
select is(pg_temp.app_decide(1, 636, pg_temp.jr(202, 703), true) ->> 'outcome', 'booked', 'is accepted by the business in the app');
select is(pg_temp.withdraw(2, 637, 703) #>> '{data,reason}', 'request_decided', 'and can no longer be withdrawn');

-- ── a person who may not book, a feature switched off, a connection revoked ──
select is(pg_temp.send(3, 640, 701) #>> '{data,state}', 'requested', 'one more request waits');
update public.workspaces set role_permissions = '{"member": []}' where id = pg_temp.u(101);
select is((pg_temp.send(2, 641, 702) #>> '{error,code}') || ':' || (pg_temp.withdraw(3, 642, 701) #>> '{error,code}'),
          'forbidden:forbidden', 'the assistant of a member who may not book is refused both');
update public.workspaces set role_permissions = '{"member": ["makeReservations"]}',
       feature_flags = feature_flags || '{"sessionRequests": false}' where id = pg_temp.u(101);
select is((pg_temp.send(2, 643, 702) #>> '{error,code}') || ':' || (pg_temp.withdraw(3, 644, 701) #>> '{error,code}'),
          'not_exposed:not_exposed', 'with the class requests off neither operation is offered');
update public.workspaces set feature_flags = feature_flags || '{"sessionRequests": true}' where id = pg_temp.u(101);
update public.mcp_connections set status = 'revoked', revoked_at = now() where local_user_id = pg_temp.u(3);
select is((pg_temp.send(3, 645, 702) #>> '{error,code}') || ':' || (pg_temp.withdraw(3, 646, 701) #>> '{error,code}'),
          'no_connection:no_connection', 'a revoked connection is refused both');
select is(pg_temp.states(203, 701), 'requested', 'and the request keeps waiting through every refusal');

select * from finish();
rollback;
