-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5255: a practitioner asks for a substitute for their own session.
--   * session_substitute_request_v1: the session's linked practitioner asks for a scheduled session not yet started;
--     the request is one pending event, read and decided by those who plan sessions. The same request id twice gives
--     one event and the same answer; another request id for the same open request is refused (asked).
--   * Refused: another practitioner's session and a person who gives no class (unknown), a session under way
--     (started), a closed one (not_scheduled), a request id reused for another note (DKO10).
--   * The session is unchanged, asked and decided. Rolled back.
begin;
select plan(15);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00052550' || lpad(n::text, 4, '0'))::uuid;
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
-- the substitute for session s asked by person n with request r and a note, kept as the setting t.<key>
create function pg_temp.ask(p_key text, n int, p_request int, p_session int, p_note text default 'A dentist appointment')
returns void language plpgsql as $f$
declare v_sql text := format('select public.session_substitute_request_v1(%L, %L, %L, %L)::text',
                             pg_temp.u(101), pg_temp.u(p_session), pg_temp.u(p_request), p_note);
begin
  perform set_config('t.' || p_key, pg_temp.run_as(n, v_sql), true);
end $f$;
create function pg_temp.got(p_key text, p_field text) returns text language sql as $f$
  select case when current_setting('t.' || p_key) like 'ERR%' then current_setting('t.' || p_key)
              else current_setting('t.' || p_key)::jsonb ->> p_field end
$f$;
create function pg_temp.session_row(p_session int) returns text language sql as $f$
  select md5(s::text) from public.sessions s where s.id = pg_temp.u(p_session)
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 the owner, 2 Ana (gives classes), 3 Eva (gives classes), 4 Dina (gives none)
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'sub5255-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 4) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Studio Stand-in', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "sessions": true}', '{"member": ["makeReservations", "viewRoster"]}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '2026-01-01');
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 0, 60, 'class', 5, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Studio 1', 'yoga', 12),
  (pg_temp.u(402), pg_temp.u(101), 'Studio 2', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana', pg_temp.u(202)),
  (pg_temp.u(502), pg_temp.u(101), 'Eva', pg_temp.u(203));
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301)), (pg_temp.u(101), pg_temp.u(502), pg_temp.u(301));
-- 711 Ana's class tomorrow; 712 Eva's class tomorrow; 713 Ana's class under way; 714 Ana's class of yesterday, closed
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state) values
  (pg_temp.u(711), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.u(401),
   date_trunc('minute', now()) + make_interval(days => 1), date_trunc('minute', now()) + make_interval(days => 1, hours => 1),
   5, 'single', 'scheduled'),
  (pg_temp.u(712), pg_temp.u(101), pg_temp.u(301), pg_temp.u(502), pg_temp.u(402),
   date_trunc('minute', now()) + make_interval(days => 1), date_trunc('minute', now()) + make_interval(days => 1, hours => 1),
   5, 'single', 'scheduled'),
  (pg_temp.u(713), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.u(401),
   now() - interval '5 minutes', now() + interval '55 minutes', 5, 'single', 'scheduled'),
  (pg_temp.u(714), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.u(401),
   date_trunc('minute', now()) - make_interval(days => 1), date_trunc('minute', now()) - make_interval(days => 1) + make_interval(hours => 1),
   5, 'single', 'completed');
do $$ begin perform set_config('t.before', pg_temp.session_row(711), true); end $$;

-- ── asking ──────────────────────────────────────────────────────────────────────────────────────────────────────────
do $$ begin perform pg_temp.ask('a', 2, 1101, 711); end $$;
select is(pg_temp.got('a', 'pending') || ' ' || pg_temp.got('a', 'replayed'), 'true false',
          'Ana asks for a substitute for her own class: the request waits for a decision');
select is((select status || ' ' || (actor_member_id = pg_temp.u(202))::text || ' ' || (subject_member_id = pg_temp.u(202))::text
                  || ' ' || (payload ->> 'service') || ' ' || (payload ->> 'note')
             from public.events where id = pg_temp.got('a', 'event_id')::uuid),
          'pending true true Yoga A dentist appointment', 'a pending event, asked by Ana, about Ana, naming the class and the note');
do $$ begin perform pg_temp.ask('a2', 2, 1101, 711); end $$;
select is(pg_temp.got('a2', 'replayed') || ' ' || (pg_temp.got('a2', 'event_id') = pg_temp.got('a', 'event_id'))::text,
          'true true', 'the same request sent again answers the same event');
select is((select count(*)::int from public.events
            where type = 'session_substitute' and payload ->> 'session_id' = pg_temp.u(711)::text),
          1, 'the same request id twice gives one event');
do $$ begin perform pg_temp.ask('a3', 2, 1102, 711); end $$;
select is(pg_temp.got('a3', 'x'), 'ERR DKO14 asked', 'asked again with another request while one is open: refused');
do $$ begin perform pg_temp.ask('a4', 2, 1101, 711, 'Another note'); end $$;
select is(pg_temp.got('a4', 'x'), 'ERR DKO10', 'the request id of another request is refused');
select is(pg_temp.session_row(711), current_setting('t.before'), 'the session is unchanged by the request');

-- ── refusals ────────────────────────────────────────────────────────────────────────────────────────────────────────
do $$ begin perform pg_temp.ask('r1', 2, 1103, 712); end $$;
select is(pg_temp.got('r1', 'x'), 'ERR DKO14 unknown', 'Ana cannot ask for Eva''s class');
do $$ begin perform pg_temp.ask('r2', 4, 1104, 711); end $$;
select is(pg_temp.got('r2', 'x'), 'ERR DKO14 unknown', 'a person who gives no class cannot ask for Ana''s');
do $$ begin perform pg_temp.ask('r3', 2, 1105, 713); end $$;
select is(pg_temp.got('r3', 'x'), 'ERR DKO14 started', 'a class under way is not asked about');
do $$ begin perform pg_temp.ask('r4', 2, 1106, 714); end $$;
select is(pg_temp.got('r4', 'x'), 'ERR DKO14 not_scheduled', 'a closed class is not asked about');

-- ── deciding: those who plan sessions; the session still unchanged ──────────────────────────────────────────────────
select is(pg_temp.run_as(2, format('select public.respond_to_event(%L, true)::text', pg_temp.got('a', 'event_id'))),
          'ERR DKN01', 'Ana does not decide her own request');
do $$ begin perform pg_temp.run_as(1, format('select public.respond_to_event(%L, true)::text', pg_temp.got('a', 'event_id'))); end $$;
select is((select status from public.events where id = pg_temp.got('a', 'event_id')::uuid), 'confirmed', 'the owner accepts it');
select is(pg_temp.session_row(711), current_setting('t.before'),
          'accepted, the session keeps its practitioner until a planner changes it');
select ok(not has_function_privilege('anon', 'public.session_substitute_request_v1(uuid, uuid, uuid, text)', 'execute'),
          'an anonymous caller may not ask');

select * from finish();
rollback;
