-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Classes joined on request (1257), the orders that race: two acceptances for the last place (one books, the other is
-- refused, or waits where the business says so); an acceptance against a withdrawal (whichever comes first wins, the
-- other is refused and changes nothing); the lapse at its exact time (a request lapses once, the job run twice decides
-- it once, a decision after it is refused, a request one second short is left); a lapse after an acceptance changes
-- nothing. Every command takes the person's lock, then the sessions, then the request, so these orders are the only
-- ones two transactions can produce. Rolled back.
begin;
select plan(20);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00009481' || lpad(n::text, 4, '0'))::uuid;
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
-- a field of an answer, or the refusal's code and reason
create function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k
              when p like 'ERR % {%' then split_part(p, ' ', 2) || ' ' || (substr(p, position('{' in p))::jsonb ->> 'reason')
              else p end
$f$;
create function pg_temp.send(p_user int, p_req int, p_session int, p_member int) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.session_join_request_send_v1(%L, %L, %L, null, %L, null)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.u(p_session), pg_temp.u(p_member)))
$f$;
create function pg_temp.jr(p_member int, p_session int) returns uuid language sql as $f$
  select id from public.session_join_requests where member_id = pg_temp.u(p_member) and session_id = pg_temp.u(p_session)
   order by created_datetime desc, id limit 1
$f$;
create function pg_temp.decide(p_user int, p_req int, p_jr uuid, p_accept boolean) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.session_join_request_decide_v1(%L, %L, %L, %L, null)::text',
    pg_temp.u(101), pg_temp.u(p_req), p_jr, p_accept))
$f$;
create function pg_temp.withdraw(p_user int, p_req int, p_jr uuid) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.session_join_request_withdraw_v1(%L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), p_jr))
$f$;
create function pg_temp.state(p_jr uuid) returns text language sql as $f$
  select state from public.session_join_requests where id = p_jr
$f$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'race9481-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Studio Races', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "sessions": true, "sessionRequests": true}', '{"member": ["makeReservations"]}');
-- 201 the owner; 202 Bea, 203 Carl, 204 Dina, 205 Eve
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n = 1, 'active', '2026-01-01' from generate_series(1, 5) n;
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery,
                             session_join) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 0, 60, 'class', 1, 'on_site', 'request');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Studio 1', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values (pg_temp.u(501), pg_temp.u(101), 'Ana');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
values (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301));
-- 711: one place in three days; 712: six places in four days; 713: six places in five days
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state)
select pg_temp.u(710 + n), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.u(401),
       date_trunc('hour', now()) + make_interval(days => 2 + n), date_trunc('hour', now()) + make_interval(days => 2 + n, hours => 1),
       case when n = 1 then 1 else 6 end, 'single', 'scheduled'
  from generate_series(1, 3) n;

-- ── two acceptances for the last place ────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.send(2, 9001, 711, 202), 'state') || '/' || pg_temp.f(pg_temp.send(3, 9002, 711, 203), 'state'),
  'requested/requested', 'two people ask for the one place');
select is(pg_temp.f(pg_temp.decide(1, 9003, pg_temp.jr(202, 711), true), 'outcome'), 'booked', 'the first acceptance books');
select is(pg_temp.f(pg_temp.decide(1, 9004, pg_temp.jr(203, 711), true), 'x'), 'DKO08 request_full',
  'the second, after it, finds the class full');
select is((select count(*)::int from public.session_bookings where session_id = pg_temp.u(711) and state = 'booked'), 1,
  'one place, one person');
select is(pg_temp.state(pg_temp.jr(203, 711)), 'requested', 'the refused acceptance leaves the request waiting');

-- ── an acceptance against a withdrawal ────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.send(4, 9010, 712, 204), 'state'), 'requested', 'Dina asks');
select is(pg_temp.f(pg_temp.withdraw(4, 9011, pg_temp.jr(204, 712)), 'state'), 'withdrawn', 'and withdraws first');
select is(pg_temp.f(pg_temp.decide(1, 9012, pg_temp.jr(204, 712), true), 'x'), 'DKO08 request_decided',
  'the acceptance that comes after is refused');
select is((select count(*)::int from public.session_bookings where session_id = pg_temp.u(712)), 0, 'and books nothing');
select is(pg_temp.f(pg_temp.send(5, 9013, 712, 205), 'state'), 'requested', 'Eve asks');
select is(pg_temp.f(pg_temp.decide(1, 9014, pg_temp.jr(205, 712), true), 'outcome'), 'booked', 'and is accepted first');
select is(pg_temp.withdraw(5, 9015, pg_temp.jr(205, 712)), 'ERR DKO09 {"state": "accepted", "reason": "request_decided"}',
  'the withdrawal that comes after is refused, saying what happened');

-- ── the lapse at its exact time ───────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.send(4, 9020, 713, 204), 'state') || '/' || pg_temp.f(pg_temp.send(2, 9021, 713, 202), 'state'),
  'requested/requested', 'two people ask to join the last class');
-- Dina's request lapses now, Bea's one second later
update public.session_join_requests set lapses_at = now() where id = pg_temp.jr(204, 713);
update public.session_join_requests set lapses_at = now() + interval '1 second' where id = pg_temp.jr(202, 713);
select is(public.session_join_requests_lapse_tick(), 1, 'the job lapses the request at its exact time');
select is(public.session_join_requests_lapse_tick(), 0, 'run again, it finds nothing more');
select is(pg_temp.state(pg_temp.jr(204, 713)) || '/' || pg_temp.state(pg_temp.jr(202, 713)), 'lapsed/requested',
  'the request one second short keeps waiting');
select is((select count(*)::int || ':' || min(e.status) || ':' || bool_and(d.decided_by_system) from public.events e
             join public.event_decisions d on d.event_id = e.id
            where e.type = 'session_join_request' and (e.payload ->> 'join_request_id')::uuid = pg_temp.jr(204, 713)),
  '1:expired:true', 'the lapse is audited once, as the system''s decision');
select is(pg_temp.f(pg_temp.decide(1, 9022, pg_temp.jr(204, 713), true), 'x'), 'DKO08 request_decided',
  'a decision after the lapse is refused');
select is(pg_temp.f(pg_temp.decide(1, 9023, pg_temp.jr(202, 713), true), 'outcome'), 'booked', 'Bea is accepted before hers lapses');
update public.session_join_requests set lapses_at = now() - interval '1 minute' where id = pg_temp.jr(202, 713);
select is(public.session_join_requests_lapse_tick() || ':' || pg_temp.state(pg_temp.jr(202, 713)), '0:accepted',
  'a lapse after the acceptance changes nothing');

select * from finish();
rollback;
