-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4399 (1017): ensure_table_guards gives a new table the guards every table carried by hand. A business's table: row level
-- security, select for its members (or for whoever holds a read permission named), client writes only where write
-- permissions are named, and the restrictive mcp_delegated_deny, so an assistant acting for a member reads nothing. A
-- table without workspace_id: the personal_native_session policy. Called twice it gives the same guards; something that
-- is not a table of public is refused. Rolled back.
begin;
select plan(15);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.run_as(p_user uuid, p_sql text, p_delegated boolean default false) returns text
language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims',
    (jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')
     || case when p_delegated then '{"client_id": "assistant"}'::jsonb else '{}'::jsonb end)::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    v := 'ERR ' || sqlstate;
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
-- a write with no answer read back (a RETURNING would apply the read policy too)
create or replace function pg_temp.write_as(p_user uuid, p_sql text) returns text language plpgsql as $f$
declare v text := 'written';
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    execute p_sql;
  exception when others then
    v := 'ERR ' || sqlstate;
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
create or replace function pg_temp.policies(p_table text) returns text language sql stable as $f$
  select string_agg(policyname || ':' || permissive || ':' || cmd, ',' order by policyname)
    from pg_policies where schemaname = 'public' and tablename = p_table
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'guards4399-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 3) n;
-- a plain member of A whose role is given manageBilling and not viewFinances
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, role_permissions) values
  (pg_temp.u(101), 'Guards A', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"member": ["manageBilling"]}');
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by) values
  (pg_temp.u(102), 'Guards B', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(2));
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(102), pg_temp.u(2), true, true, 'active'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active');

create table public.guards4399_notes (id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id), body text);
create table public.guards4399_books (id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id), body text);
create table public.guards4399_installation (id int primary key, body text);
create table public.guards4399_drop (id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id), body text);
insert into public.guards4399_notes (workspace_id, body) values (pg_temp.u(101), 'a note');
insert into public.guards4399_books (workspace_id, body) values (pg_temp.u(101), 'a book');

select public.ensure_table_guards('public.guards4399_notes');
select public.ensure_table_guards('public.guards4399_books', array['viewFinances'], array['manageBilling']);
select public.ensure_table_guards('public.guards4399_installation');
-- read for viewFinances, write for manageBilling: the plain member of A holds the second only
select public.ensure_table_guards('public.guards4399_drop', array['viewFinances'], array['manageBilling']);

-- ── a business's table, read by its members ──
select is((select relrowsecurity from pg_class where oid = 'public.guards4399_notes'::regclass), true, 'row level security is on');
select is(pg_temp.policies('guards4399_notes'), 'guards4399_notes_select:PERMISSIVE:SELECT,mcp_delegated_deny:RESTRICTIVE:ALL',
  'a read policy and the restrictive mcp_delegated_deny, nothing else');
select is(pg_temp.run_as(pg_temp.u(1), 'select count(*)::text from public.guards4399_notes'), '1', 'a member of the business reads its row');
select is(pg_temp.run_as(pg_temp.u(2), 'select count(*)::text from public.guards4399_notes'), '0', 'a member of another business does not');
select is(pg_temp.run_as(pg_temp.u(1), 'select count(*)::text from public.guards4399_notes', true), '0',
  'an assistant acting for the member reads nothing');
select is(pg_temp.run_as(pg_temp.u(1), format('insert into public.guards4399_notes (workspace_id, body) values (%L, ''x'') returning id::text', pg_temp.u(101))),
  'ERR 42501', 'no client writes a table whose migration named no write permission');
select is(has_table_privilege('anon', 'public.guards4399_notes', 'select'), false, 'anon holds nothing');

-- ── read and write permissions named ──
select is(pg_temp.policies('guards4399_books'),
  'guards4399_books_delete:PERMISSIVE:DELETE,guards4399_books_insert:PERMISSIVE:INSERT,guards4399_books_select:PERMISSIVE:SELECT,guards4399_books_update:PERMISSIVE:UPDATE,mcp_delegated_deny:RESTRICTIVE:ALL',
  'named write permissions add one policy per verb, none for all');
select ok((select qual from pg_policies where tablename = 'guards4399_books' and policyname = 'guards4399_books_select') ~ 'workspaces_permitting',
  'a named read permission narrows the read to whoever holds it');
select is(pg_temp.run_as(pg_temp.u(1), format('insert into public.guards4399_books (workspace_id, body) values (%L, ''y'') returning body', pg_temp.u(101))),
  'y', 'whoever holds the write permission writes');

select is(pg_temp.write_as(pg_temp.u(3), format('insert into public.guards4399_drop (workspace_id, body) values (%L, ''z'')', pg_temp.u(101))),
  'written', 'a writer without the read permission writes');
select is(pg_temp.run_as(pg_temp.u(3), 'select count(*)::text from public.guards4399_drop'), '0',
  'and reads nothing: writing never lets anyone read');

-- ── again, and a table without a business ──
select public.ensure_table_guards('public.guards4399_notes');
select is(pg_temp.policies('guards4399_notes'), 'guards4399_notes_select:PERMISSIVE:SELECT,mcp_delegated_deny:RESTRICTIVE:ALL',
  'called again, the same guards');
select is(pg_temp.policies('guards4399_installation'), 'mcp_delegated_deny:RESTRICTIVE:ALL,personal_native_session:RESTRICTIVE:ALL',
  'a table without workspace_id is a personal surface');
select throws_ok($$ select public.ensure_table_guards('public.members_pkey') $$, 'DK409', null, 'something that is not a table of public is refused');

select * from finish();
rollback;
