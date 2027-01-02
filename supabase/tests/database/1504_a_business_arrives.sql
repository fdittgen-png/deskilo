-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What the server keeps of a business that came in (scripts/business_move.py in): a reference of the old server leads to the record,
-- for whoever may read that record and in the same words for everybody else; who the old sign-ins were is told to nobody; and a
-- business that arrived rests like any other, for the guard, the jobs and the operator. Rolled back.
begin;
select plan(24);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8502-%s', lpad(n::text, 12, '0'))::uuid
$f$;
-- a statement as person n, with the second factor unless p_aal says otherwise: its answer, or ERR, the code and the reason
create or replace function pg_temp.as_user(n int, p_sql text, p_aal text default 'aal2') returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', p_aal)::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || case when d like '{%' then d::jsonb ->> 'reason' end, '');
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
-- a statement of the server itself, as in a transaction of its own: the rows it wrote, or the code of its refusal
create or replace function pg_temp.writes(p_sql text) returns text language plpgsql as $f$
declare n bigint;
begin
  perform set_config('deskilo.at_rest', '', true), set_config('deskilo.rest_lets', '', true);
  execute p_sql;
  get diagnostics n = row_count;
  return n::text;
exception when others then return sqlstate;
end $f$;
create or replace function pg_temp.shop(p_name text) returns uuid language sql stable as $f$
  select id from public.workspaces where name = p_name and environment = 'dev'
$f$;
create or replace function pg_temp.person(p_name text, n int) returns uuid language sql stable as $f$
  select id from public.members where workspace_id = pg_temp.shop(p_name) and user_id = pg_temp.u(n)
$f$;
-- what person n is told about the record with this id on this server
create or replace function pg_temp.told(n int, p_server uuid, p_table text, p_id uuid) returns text language sql as $f$
  select pg_temp.as_user(n, format('select (r ->> ''found'') || coalesce('' '' || (r ->> ''table''), '''') from public.record_by_origin(%L, %L, %L) r', p_server, p_table, p_id))
$f$;
-- person 1 runs the server, 2 owns the business that came, 3 another one, 4 is a member of the first
do $$
declare r text;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'rest-' || n || '@test.example', '', now(), now(), now()
    from generate_series(1, 4) n;
  insert into public.platform_admins (user_id) values (pg_temp.u(1));
  r := pg_temp.as_user(2, format('select public.create_workspace_once(%L, ''Moved shop'', ''FR'', ''EUR'', ''Europe/Paris'', ''dev'', false, ''{}'')::text', pg_temp.u(11)));
  if r like 'ERR%' then raise exception 'fixture: %', r; end if;
  r := pg_temp.as_user(3, format('select public.create_workspace_once(%L, ''Other shop'', ''FR'', ''EUR'', ''Europe/Paris'', ''dev'', false, ''{}'')::text', pg_temp.u(12)));
  if r like 'ERR%' then raise exception 'fixture: %', r; end if;
  insert into public.members (workspace_id, user_id, status) values (pg_temp.shop('Moved shop'), pg_temp.u(4), 'active');
  insert into public.levels (id, workspace_id, name) values (pg_temp.u(21), pg_temp.shop('Moved shop'), 'Ground');
  insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u(22), pg_temp.shop('Moved shop'), 'S1', 'Paper');
end $$;
-- u(31) and u(32) are the servers it came from, one after the other: the second move brings the lines of the first along
insert into public.business_moves (id, workspace_id, from_server, from_network_id, copy_fingerprint, row_counts, moved_at)
select m.id, pg_temp.shop('Moved shop'), m.from_server, 'x', repeat('a', 64), '{}', m.moved_at
  from (values (pg_temp.u(41), pg_temp.u(31), now() - interval '1 year'), (pg_temp.u(42), pg_temp.u(32), now())) m(id, from_server, moved_at);
insert into public.record_origins (move_id, workspace_id, table_name, record_id)
select m, pg_temp.shop('Moved shop'), t.name, t.id from (values ('levels', pg_temp.u(21)), ('suppliers', pg_temp.u(22))) t(name, id), unnest(array[pg_temp.u(41), pg_temp.u(42)]) m;
insert into public.moved_people (move_id, workspace_id, old_user_id) values (pg_temp.u(42), pg_temp.shop('Moved shop'), pg_temp.u(51));

-- ── the record behind a reference ───────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.told(2, pg_temp.u(31), 'suppliers', pg_temp.u(22)), 'true suppliers', 'the owner finds a record by its reference of the first server');
select is(pg_temp.told(2, pg_temp.u(32), 'suppliers', pg_temp.u(22)), 'true suppliers', 'and by that of the second');
select is(pg_temp.told(4, pg_temp.u(31), 'levels', pg_temp.u(21)), 'true levels', 'a member finds what a member may read');
select is(pg_temp.told(4, pg_temp.u(31), 'suppliers', pg_temp.u(22)), 'false', 'and is not told about a record that is not theirs');
select is(pg_temp.told(3, pg_temp.u(31), 'levels', pg_temp.u(21)), 'false', 'nobody of another business is told either');
select is(pg_temp.told(2, pg_temp.u(31), 'levels', pg_temp.u(29)), 'false', 'which is what is said of a record that is not there');
select is(pg_temp.told(2, pg_temp.u(33), 'levels', pg_temp.u(21)), 'false', 'of a server it never was on');
select is(pg_temp.told(2, pg_temp.u(31), 'auth.users', pg_temp.u(2)), 'false', 'and of a table that is none of a business');
select is(pg_temp.as_user(2, format('select public.record_readable(''levels t; select 1'', %L)::text', pg_temp.u(21))), 'false', 'a name is a name, never a part of a query');
select ok(not has_function_privilege('anon', 'public.record_by_origin(uuid, text, uuid)', 'execute') and not has_function_privilege('anon', 'public.record_readable(text, uuid)', 'execute'),
  'without a sign-in nothing is asked');
select is(pg_temp.as_user(4, 'select string_agg(distinct table_name, '','') from public.record_origins'), 'levels', 'the lines themselves say no more than the question');
select is(pg_temp.as_user(3, 'select count(*)::text from public.record_origins'), '0', 'and nothing to another business');

-- ── what is told to nobody ──────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.as_user(4, 'select count(*)::text from (select id, workspace_id, from_server, moved_at from public.business_moves) m'), '2', 'a member sees where the business came from');
select is(pg_temp.as_user(2, 'select max(copy_fingerprint) from public.business_moves'), 'ERR 42501', 'the print of the copy stays with the server');
select is((select string_agg(t || ' ' || pg_temp.as_user(p, format('select count(*)::text from public.%I', t)), ', ' order by t, p)
             from unnest(array['moved_people', 'moved_people_places', 'moved_rows_waiting']) t, unnest(array[2]) p),
  'moved_people ERR 42501, moved_people_places ERR 42501, moved_rows_waiting ERR 42501', 'not even the owner reads who the old sign-ins were');
select is((select string_agg(t || ' ' || pg_temp.as_user(2, format('delete from public.%I returning ''gone''', t)), ', ' order by t)
             from unnest(array['business_moves', 'record_origins', 'moved_people']) t),
  'business_moves ERR 42501, moved_people ERR 42501, record_origins ERR 42501', 'and nobody signed in changes a line');

-- ── at rest since it came ───────────────────────────────────────────────────────────────────────────────────────────
insert into public.businesses_at_rest (workspace_id, reason) values (pg_temp.shop('Moved shop'), 'arrived');
select is(pg_temp.as_user(1, 'select public.operator_businesses_at_rest_v1() #>> ''{0,reason}'''), 'arrived', 'the operator sees the business in the list of those that rest');
select is(pg_temp.as_user(2, format('select public.business_rest_v1(%L) ->> ''reason''', pg_temp.shop('Moved shop'))), 'arrived', 'and its owner reads why');
select ok(public.business_at_rest(pg_temp.shop('Moved shop')), 'every job, inbox and function that asks is told that it rests');
select is(pg_temp.writes(format('update public.levels set name = ''First'' where id = %L', pg_temp.u(21))), 'DKR24', 'the server itself writes nothing to it');
select is(pg_temp.writes(format('insert into public.record_origins (move_id, workspace_id, table_name, record_id) values (%L, %L, ''levels'', %L)', pg_temp.u(42), pg_temp.shop('Moved shop'), pg_temp.u(23))),
  'DKR24', 'nor to what is kept of the move');
select is(pg_temp.as_user(1, format('select public.operator_wake_business_v1(%L)::text', pg_temp.shop('Moved shop'))), 'ERR DKR26 arrived', 'and it is not woken before it is switched over');
-- business_move_people_v1 has the word as a key of its answer and asks for no reason.
-- The reason is looked at by the calls of the operator and by what tells it, and by nothing that lets a business work.
-- business_move_people_v1 asks for no reason: the word is the name of a line in its answer. businesses_back asks, so that a business that
-- came back by a move of its own is not taken for one that a restored backup brought.
-- operator_show_business_v1 lets visitors look at such a copy and leaves its reason as it is, so it still never starts that way (#5760).
select is((select string_agg(p.proname, ', ' order by p.proname collate "C") from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prosrc ~ '''arrived'''),
  'business_connections_v1, business_move_people_v1, business_move_start, businesses_back, operator_rest_business_v1, operator_show_business_v1, operator_shown_businesses_v1, operator_wake_business_v1', 'only the start of its move and the calls of the operator treat a business that arrived otherwise than one that rests for another reason');
select is(pg_temp.writes(format('update public.levels set name = ''First'' where workspace_id = %L', pg_temp.shop('Other shop'))), '0', 'the other business works on');
select * from finish();
rollback;
