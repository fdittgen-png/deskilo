-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The owner of a business that came from another server reads who has come: with their code, without one, or not yet. Nobody else reads
-- it, and no answer holds a code or its fingerprint. "New shop" and its live room "New live" came; "Other shop" did not. Rolled back.
begin;
select no_plan();

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8510-%s', lpad(n::text, 12, '0'))::uuid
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
create or replace function pg_temp.shop(p_name text) returns uuid language sql stable as $f$
  select id from public.workspaces where name = p_name
$f$;
-- what person n is told for a code: yes, or the refusal
create or replace function pg_temp.conf(n int, p_code text) returns text language sql as $f$
  select coalesce(r ->> 'refused' || ' ' || (r ->> 'reason') || coalesce(' ' || (r ->> 'day'), ''), 'yes ' || (r ->> 'name'))
    from (select pg_temp.as_user(n, format('select public.business_move_confirm_v1(%L)::text', p_code))::jsonb as r) x
$f$;
-- what person n reads about who has come
create or replace function pg_temp.list(n int, p_shop text default 'New live', p_aal text default 'aal2') returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.business_move_people_v1(%L)::text', pg_temp.shop(p_shop)), p_aal)
$f$;
-- the same, a word for each person: name, how, in which room, membership
create or replace function pg_temp.short(n int, p_shop text default 'New live') returns text language sql as $f$
  select string_agg(concat_ws('/', p ->> 'name', p ->> 'how', (select string_agg(r, '+') from jsonb_array_elements_text(case when jsonb_typeof(p -> 'rooms') = 'array' then p -> 'rooms' else '[]' end) r), p ->> 'status', case when p ->> 'came_at' is not null then 'day' end), ', ')
    from jsonb_array_elements(pg_temp.list(n, p_shop)::jsonb -> 'people') p
$f$;

-- 3 owns the business that came, 7 another one; 14 and 15 are accounts here, 16 becomes an administrator
do $$
declare r text; p text[];
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'come-' || n || '@test.example', '', now(), now(), now()
    from generate_series(1, 19) n;
  foreach p slice 1 in array array[['3', 'New shop', '32'], ['3', 'New live', '33'], ['7', 'Other shop', '34']] loop
    r := pg_temp.as_user(p[1]::int, format('select public.create_workspace_once(%L, %L, ''FR'', ''EUR'', ''Europe/Paris'', ''dev'', false, ''{}'')::text', pg_temp.u(p[3]::int), p[2]));
    if r like 'ERR%' then raise exception 'fixture: %', r; end if;
  end loop;
  update public.profiles set display_name = case id when pg_temp.u(3) then 'Olga Owner' when pg_temp.u(14) then 'Anna New' when pg_temp.u(15) then 'Cleo New' when pg_temp.u(17) then 'Theo Taker' else 'Rita Right' end
   where id in (pg_temp.u(3), pg_temp.u(14), pg_temp.u(15), pg_temp.u(16), pg_temp.u(17));
end $$;
set local session_replication_role = replica;
update public.workspaces set environment = 'prod', pair_id = pg_temp.u(50) where id = pg_temp.shop('New live');
update public.workspaces set pair_id = pg_temp.u(50) where id = pg_temp.shop('New shop');
insert into public.members (id, workspace_id, company_id, status, managed_name, person_id)
select pg_temp.u(m.id), pg_temp.shop(m.shop), pg_temp.shop(m.shop), m.status, m.name, gen_random_uuid()
  from (values (104, 'New live', 'active', 'Anna Old'), (114, 'New shop', 'active', 'Anna Old'), (105, 'New live', 'active', 'Ben Old'),
               (106, 'New shop', 'pending', 'Cleo Old'), (107, 'New live', 'paused', ''), (108, 'New live', 'exited', 'Eva Old')) m(id, shop, status, name);
insert into public.members (id, workspace_id, company_id, user_id, status, is_admin, person_id)
values (pg_temp.u(116), pg_temp.shop('New live'), pg_temp.shop('New live'), pg_temp.u(16), 'active', true, gen_random_uuid());
insert into public.directory_people (id) select person_id from public.members where id = any (array(select pg_temp.u(n) from generate_series(104, 116) n));
insert into public.managed_identities (member_id, workspace_id, company_id, identity)
values (pg_temp.u(107), pg_temp.shop('New live'), pg_temp.shop('New live'), '{"first_name": "Dan", "last_name": "Old"}');
set local session_replication_role = origin;

select is(pg_temp.list(3), '{"people": [], "arrived": false}', 'a business that did not come from another server has no list');
insert into public.business_moves (id, workspace_id, from_server, copy_fingerprint)
select pg_temp.u(41), pg_temp.shop(s), pg_temp.u(80), repeat('a', 64) from unnest(array['New shop', 'New live']) s;
insert into public.moved_people (move_id, workspace_id, old_user_id, member_id, code_print)
select pg_temp.u(41), pg_temp.shop(p.shop), pg_temp.u(p.old), pg_temp.u(p.member), public.business_move_print('code' || (p.old - 50))
  from (values ('New live', 54, 104), ('New shop', 54, 114), ('New live', 55, 105), ('New shop', 56, 106), ('New live', 57, 107), ('New live', 58, 108)) p(shop, old, member);
insert into public.moved_people (move_id, workspace_id, old_user_id, member_id, code_print, new_user_id, confirmed_at)
select pg_temp.u(41), m.workspace_id, pg_temp.u(53), m.id, public.business_move_print('code3'), pg_temp.u(3), now() from public.members m where m.user_id = pg_temp.u(3) and m.is_owner
   and m.workspace_id in (pg_temp.shop('New shop'), pg_temp.shop('New live'));

-- ── who has come ────────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.short(3), 'Anna Old/waiting/active, Ben Old/waiting/active, Cleo Old/waiting/pending, Dan Old/waiting/paused, Olga Owner/you/active/day',
  'before anybody came: each person once, though Anna is in both rooms; who has left and who never came from there are not on it');
select is(pg_temp.short(3, 'New shop'), pg_temp.short(3), 'asked from the test room it is the same list');
-- person n takes the member record m as an invitation gives it: without the code of the old server
create or replace function pg_temp.takes(n int, m int) returns void language plpgsql as $f$
begin
  set local session_replication_role = replica;
  update public.members set user_id = pg_temp.u(n), claimed_at = now() where id = pg_temp.u(m);
  set local session_replication_role = origin;
end $f$;
savepoint one_room_alone;
select pg_temp.takes(17, 114);
select is(pg_temp.short(3), 'Anna Old/without_code/test/active/day, Ben Old/waiting/active, Cleo Old/waiting/pending, Dan Old/waiting/paused, Olga Owner/you/active/day',
  'somebody took only the record of the test room: the person reads as come without a code, and the entry names the room');
rollback to savepoint one_room_alone;
select is(pg_temp.conf(14, 'code4'), 'yes New live', 'Anna confirms with her code');
savepoint two_accounts;
select pg_temp.takes(17, 114);
select is(pg_temp.short(3), 'Anna New/without_code/test/active/day, Ben Old/waiting/active, Cleo Old/waiting/pending, Dan Old/waiting/paused, Olga Owner/you/active/day',
  'her two records are held by two accounts: she does not read as come with a code');
rollback to savepoint two_accounts;
select is(pg_temp.conf(15, 'code6'), 'yes New shop', 'Cleo confirms with the own code, in the test room');
select pg_temp.takes(15, 105);
select is(pg_temp.short(3), 'Anna New/code/active/day, Cleo New/without_code/live/active/day, Cleo New/code/pending/day, Dan Old/waiting/paused, Olga Owner/you/active/day',
  'a code proves the record it was made for: the record of Ben, which Cleo took by an invitation, reads as taken without one');

-- ── who reads it, and what is never in it ───────────────────────────────────────────────────────────────────────────
select is(pg_temp.list(16), 'ERR DKR27 not_owner', 'an administrator who does not own the business reads no list');
select is(pg_temp.list(14), 'ERR DKR27 not_owner', 'nor does a member');
select is(pg_temp.list(7), 'ERR DKR27 not_owner', 'nor the owner of another business');
select is(pg_temp.list(3, 'New live', 'aal1'), 'ERR DKR27 second_factor', 'the owner needs the second factor');
savepoint an_assistant;
create or replace function public.mcp_is_delegated() returns boolean language sql stable as $f$ select true $f$;
select is(pg_temp.list(3), 'ERR DKR27 not_owner', 'an assistant of the owner reads no list');
rollback to savepoint an_assistant;
select is((select count(*)::int from public.moved_people p where pg_temp.list(3) like '%' || p.code_print || '%' or pg_temp.list(3) like '%' || p.used_code || '%'), 0,
  'no code and no fingerprint is in the answer');
select is(has_function_privilege('anon', 'public.business_move_people_v1(uuid)', 'execute'), false, 'nobody calls it without a sign-in');

select * from finish();
rollback;
