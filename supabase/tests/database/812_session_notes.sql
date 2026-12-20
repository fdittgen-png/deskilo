-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5253: a logistical note per session, from the roster.
--   * session_note_write_v1 / session_note_v1: the session's linked practitioner (viewRoster) writes and reads the note
--     of their own session; whoever books for any practitioner (the owner) reads it too. Who wrote it last and when are
--     kept. An empty note removes it; the bound is 500 characters, in the command and in the table.
--   * Refused: another practitioner with viewRoster but no booking rights reads and writes nothing of it
--     (DKO14 not_assigned); someone of no business right is refused (DKN01); a longer note (DKO14 note); an unknown
--     session (DKO14 unknown).
--   * Directly, the table is read only by whoever books for any practitioner. Rolled back.
begin;
select plan(16);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00052530' || lpad(n::text, 4, '0'))::uuid;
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
-- the note of session s written by person n, kept as the setting t.<key>
create function pg_temp.write(p_key text, n int, p_session int, p_note text) returns void language plpgsql as $f$
begin
  perform set_config('t.' || p_key, pg_temp.run_as(n, format('select public.session_note_write_v1(%L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_session), p_note)), true);
end $f$;
-- the note of session s read by person n, kept as the setting t.<key>
create function pg_temp.read(p_key text, n int, p_session int) returns void language plpgsql as $f$
begin
  perform set_config('t.' || p_key, pg_temp.run_as(n, format('select public.session_note_v1(%L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_session))), true);
end $f$;
create function pg_temp.got(p_key text, p_field text) returns text language sql as $f$
  select case when current_setting('t.' || p_key) like 'ERR%' then current_setting('t.' || p_key)
              else coalesce(current_setting('t.' || p_key)::jsonb ->> p_field, 'null') end
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 the owner, 2 Ana (gives classes), 3 Eva (gives classes), 4 a stranger to the business
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'note5253-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 4) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Studio Notes', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "sessions": true}', '{"member": ["makeReservations", "viewRoster"]}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01');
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
-- 711 Ana's class tomorrow; 712 Eva's class tomorrow; 714 Ana's class of yesterday, closed
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state) values
  (pg_temp.u(711), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.u(401),
   date_trunc('minute', now()) + make_interval(days => 1), date_trunc('minute', now()) + make_interval(days => 1, hours => 1),
   5, 'single', 'scheduled'),
  (pg_temp.u(712), pg_temp.u(101), pg_temp.u(301), pg_temp.u(502), pg_temp.u(402),
   date_trunc('minute', now()) + make_interval(days => 1), date_trunc('minute', now()) + make_interval(days => 1, hours => 1),
   5, 'single', 'scheduled'),
  (pg_temp.u(714), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.u(401),
   date_trunc('minute', now()) - make_interval(days => 1), date_trunc('minute', now()) - make_interval(days => 1) + make_interval(hours => 1),
   5, 'single', 'completed');

-- ── the assigned practitioner writes and reads ──────────────────────────────────────────────────────────────────────
do $$ begin perform pg_temp.write('w', 2, 711, '  Room changed: Studio 2. Bring mats.  '); end $$;
select is(pg_temp.got('w', 'note'), 'Room changed: Studio 2. Bring mats.', 'Ana writes the note of her own class, trimmed');
select is((select (modified_by_user = pg_temp.u(2))::text || ' ' || (modified_datetime is not null)::text
             from public.session_notes where session_id = pg_temp.u(711)),
          'true true', 'who wrote it and when are kept');
select is(pg_temp.got('w', 'written_at') <> 'null', true, 'the answer says when it was written');
do $$ begin perform pg_temp.read('r', 2, 711); end $$;
select is(pg_temp.got('r', 'note'), 'Room changed: Studio 2. Bring mats.', 'Ana reads it');
do $$ begin perform pg_temp.read('o', 1, 711); end $$;
select is(pg_temp.got('o', 'note'), 'Room changed: Studio 2. Bring mats.', 'whoever books for anyone reads it too');
do $$ begin perform pg_temp.write('c', 2, 714, repeat('x', 500)); end $$;
select is(char_length(pg_temp.got('c', 'note')), 500, 'a note of 500 characters on a closed class is kept');

-- ── refusals ────────────────────────────────────────────────────────────────────────────────────────────────────────
do $$ begin perform pg_temp.read('e1', 3, 711); end $$;
select is(pg_temp.got('e1', 'x'), 'ERR DKO14 not_assigned', 'Eva does not read the note of Ana''s class');
do $$ begin perform pg_temp.write('e2', 3, 711, 'Cancelled'); end $$;
select is(pg_temp.got('e2', 'x') || ' ' || (select body from public.session_notes where session_id = pg_temp.u(711)),
          'ERR DKO14 not_assigned Room changed: Studio 2. Bring mats.', 'nor writes it: the note is unchanged');
do $$ begin perform pg_temp.read('s', 4, 711); end $$;
select is(pg_temp.got('s', 'x'), 'ERR DKN01', 'a stranger to the business is refused');
do $$ begin perform pg_temp.write('l', 2, 711, repeat('x', 501)); end $$;
select is(pg_temp.got('l', 'x'), 'ERR DKO14 note', 'a note longer than 500 characters is refused');
do $$ begin perform pg_temp.read('u', 2, 799); end $$;
select is(pg_temp.got('u', 'x'), 'ERR DKO14 unknown', 'a session that does not exist is unknown');
select throws_ok(format('insert into public.session_notes (workspace_id, session_id, body) values (%L, %L, %L)',
                        pg_temp.u(101), pg_temp.u(712), repeat('x', 501)),
                 '23514', null, 'the table holds the same bound');

-- ── reading the table directly; removing ────────────────────────────────────────────────────────────────────────────
select is(pg_temp.run_as(2, 'select count(*)::text from public.session_notes')
            || ' ' || pg_temp.run_as(1, 'select count(*)::text from public.session_notes'),
          '0 2', 'directly, only whoever books for anyone reads the notes');
do $$ begin perform pg_temp.write('d', 2, 711, '   '); end $$;
select is(pg_temp.got('d', 'note') || ' ' || (select count(*) from public.session_notes where session_id = pg_temp.u(711))::text,
          'null 0', 'an empty note removes it');
select ok(not has_function_privilege('anon', 'public.session_note_v1(uuid, uuid)', 'execute')
          and not has_function_privilege('anon', 'public.session_note_write_v1(uuid, uuid, text)', 'execute'),
          'an anonymous caller may neither read nor write');
select ok(not has_function_privilege('authenticated', 'public.session_note_session(uuid, uuid)', 'execute'),
          'the guard is not called on its own');

select * from finish();
rollback;
