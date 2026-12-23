-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4689 (1103): a member of the business reads the name of each teacher who agreed to be shown and is not retired --
-- the name only. A teacher who did not agree, or retired, is not named; someone who is not a member reads nothing.
-- Rolled back.
begin;
select plan(5);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00004689' || lpad(n::text, 4, '0'))::uuid;
$$;
-- as person n: the teachers' names read, in order
create function pg_temp.names(n int) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select string_agg(t.name, ',' order by t.name) into v from public.session_teachers_v1(pg_temp.u(101)) t;
  execute 'reset role';
  return coalesce(v, '');
end $f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 the owner, 2 a member, 3 someone of another business
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'teachers4689-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Studio Teachers', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"services": true, "sessions": true}'),
  (pg_temp.u(102), 'Elsewhere', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(3), '{"services": true, "sessions": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(102), pg_temp.u(3), true, true, 'active', '2026-01-01');
-- Ana agreed, Ben did not, Chloé agreed and retired
insert into public.session_practitioners (id, workspace_id, display_name, public_lines, public_consent, retired_at) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana', 'Ten years of yoga', true, null),
  (pg_temp.u(502), pg_temp.u(101), 'Ben', '', false, null),
  (pg_temp.u(503), pg_temp.u(101), 'Chloé', '', true, now() - interval '1 day');

select is(pg_temp.names(2), 'Ana', 'a member reads the name of the teacher who agreed to be shown');
select is(pg_temp.names(1), 'Ana,Ben', 'the owner, who books for anyone, reads every teacher who still works here');
select is(pg_temp.names(3), '', 'someone who is not a member of the business reads nothing');
select is(pg_get_function_result('public.session_teachers_v1(uuid)'::regprocedure),
          'TABLE(practitioner_id uuid, name text, agreed boolean)',
          'the name and whether the teacher agreed to be shown: nothing else of a teacher is read');
select ok(not has_function_privilege('anon', 'public.session_teachers_v1(uuid)', 'execute'), 'an anonymous caller may not ask');

select * from finish();
rollback;
