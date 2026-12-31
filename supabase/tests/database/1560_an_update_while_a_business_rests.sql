-- SPDX-License-Identifier: AGPL-3.0-or-later
-- An update of the server that writes rows while a business rests: without rest_lets_migration it is refused as a whole, with it
-- every row is written, the business still rests and refuses the next write, and no right of a person is counted. Rolled back.
begin;
select plan(26);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8560-%s', lpad(n::text, 12, '0'))::uuid
$f$;
-- a statement as person n with the second factor: its answer, or ERR and the code
create or replace function pg_temp.as_user(n int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then v := 'ERR ' || sqlstate;
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
-- a statement of a migration, as in a transaction of its own, with the two calls around it when p_let says so:
-- the rows it wrote, or the code of its refusal
create or replace function pg_temp.update_says(p_sql text, p_let boolean) returns text language plpgsql as $f$
declare n bigint;
begin
  perform set_config('deskilo.at_rest', '', true), set_config('deskilo.rest_lets', '', true);
  if p_let then perform public.rest_lets_migration(); end if;
  execute p_sql;
  get diagnostics n = row_count;
  if p_let then perform public.rest_lets_nobody(); end if;
  return n::text;
exception when others then return sqlstate;
end $f$;
-- the answer to a call as the role p_role
create or replace function pg_temp.as_role(p_role text, p_sql text) returns text language plpgsql as $f$
declare v text := 'ran';
begin
  execute format('set local role %I', p_role);
  begin
    execute p_sql;
  exception when others then v := sqlstate;
  end;
  reset role;
  return v;
end $f$;
create or replace function pg_temp.shop(p_name text) returns uuid language sql stable as $f$
  select id from public.workspaces where name = p_name and environment = 'dev'
$f$;

-- person 1 runs the server, 2 owns the business that rests, 3 the one that works on
do $$
declare r text;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'update-' || n || '@test.example', '', now(), now(), now()
    from generate_series(1, 3) n;
  insert into public.platform_admins (user_id) values (pg_temp.u(1));
  r := pg_temp.as_user(2, format('select public.create_workspace_once(%L, ''Rest shop'', ''FR'', ''EUR'', ''Europe/Paris'', ''dev'', false, ''{}'')::text', pg_temp.u(11)));
  if r like 'ERR%' then raise exception 'fixture: %', r; end if;
  r := pg_temp.as_user(3, format('select public.create_workspace_once(%L, ''Open shop'', ''FR'', ''EUR'', ''Europe/Paris'', ''dev'', false, ''{}'')::text', pg_temp.u(12)));
  if r like 'ERR%' then raise exception 'fixture: %', r; end if;
end $$;
create table public.update_probe (id uuid primary key default gen_random_uuid(), workspace_id uuid not null references public.workspaces(id) on delete cascade, note text);
do $$ begin perform public.ensure_system_columns('update_probe'); end $$;
-- every note of the probe, in the order of the rows
create or replace function pg_temp.notes() returns text language sql stable as $f$
  select string_agg(note, ' ' order by note collate "C") from public.update_probe
$f$;
insert into public.update_probe (workspace_id, note) values (pg_temp.shop('Rest shop'), 'a1'), (pg_temp.shop('Rest shop'), 'a2'), (pg_temp.shop('Open shop'), 'b1');

-- ── who may call the two ────────────────────────────────────────────────────────────────────────────────────────────
select is((select string_agg(r || ' ' || f, ', ') from unnest(array['anon', 'authenticated', 'service_role']) r,
             unnest(array['public.rest_lets_migration()', 'public.rest_lets_nobody()']) f where has_function_privilege(r, f, 'execute')),
  null, 'neither function is open to a role an app or a server function uses');
select is(pg_temp.as_role(r, 'select public.rest_lets_migration()'), '42501', r || ' is refused the first')
  from unnest(array['anon', 'authenticated', 'service_role']) r;
select is(pg_temp.as_role(r, 'select public.rest_lets_nobody()'), '42501', r || ' is refused the second')
  from unnest(array['anon', 'authenticated', 'service_role']) r;
select is((select string_agg(p.proname, ', ') from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prosrc ~ 'rest_lets_(migration|nobody)'),
  null, 'and no function of the server calls them for somebody');

-- ── nothing rests ───────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.update_says('update public.update_probe set note = note', true), '3', 'on a server where nothing rests the update writes every row');

-- ── one business rests ──────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.as_user(1, format('select public.operator_rest_business_v1(%L, ''moving_away'', '''') ->> ''at_rest''', pg_temp.shop('Rest shop'))),
  'true', 'the operator puts one business to rest');
select is(pg_temp.update_says('update public.update_probe set note = note || ''x''', false), 'DKR24', 'an update of all rows is refused');
select is(pg_temp.notes(), 'a1 a2 b1', 'as a whole: no row of either business is changed');
select is(pg_temp.update_says('update public.update_probe set note = note || ''x''', true), '3', 'between the two calls the same update writes every row');
select is(pg_temp.notes(), 'a1x a2x b1x', 'of both businesses');
select is(current_setting('deskilo.rest_lets', true), '', 'and nothing is let through any longer');
select throws_ok(format('insert into public.update_probe (workspace_id) values (%L)', pg_temp.shop('Rest shop')), 'DKR24', null,
  'the next write of the same transaction is refused');
select is(pg_temp.update_says('update public.workspaces set name = name', false), 'DKR24', 'an update of the businesses themselves is refused');
select is(pg_temp.update_says('update public.workspaces set name = name', true), (select count(*)::text from public.workspaces), 'and writes each of them between the two calls');
select is(pg_temp.update_says('insert into public.update_probe (workspace_id, note) select id, ''new'' from public.workspaces where name in (''Rest shop'', ''Open shop'')', true),
  '2', 'new rows come in the same way');
select is(pg_temp.update_says('delete from public.update_probe where note = ''new''', true), '2', 'and rows are taken away');
select is(pg_temp.update_says('truncate public.update_probe', true), 'DKR24', 'a whole table is not emptied, with the calls or without');

-- ── it rests as before ──────────────────────────────────────────────────────────────────────────────────────────────
select is((select count(*) || ' ' || min(reason) from public.businesses_at_rest), '1 moving_away', 'the business is still at rest');
select is((select max(rights_used) || ' ' || (max(right_last_at) is null) from public.businesses_at_rest), '0 true', 'no right of a person is counted');
select is(pg_temp.update_says(format('update public.update_probe set note = ''y'' where workspace_id = %L', pg_temp.shop('Rest shop')), false), 'DKR24', 'a write to it is refused again');
select is(pg_temp.update_says(format('update public.update_probe set note = ''y'' where workspace_id = %L', pg_temp.shop('Open shop')), false), '1', 'the other business works on');

-- the call names those that rest when it is made, and nothing else
do $$ begin perform set_config('deskilo.at_rest', '', true); perform public.rest_lets_migration(); end $$;
select is(current_setting('deskilo.rest_lets', true), pg_temp.shop('Rest shop')::text, 'the call names the business at rest and no other');
do $$ begin perform public.rest_lets_nobody(); end $$;
select * from finish();
rollback;
