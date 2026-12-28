-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A server takes a set number of businesses. With room for two more, the third is refused and nothing of it is written, while the
-- test copy of the second passes; a creation repeated with its key still answers. Then: closed by the operator, a number below what
-- is there, nobody signed in, the notice at 80 percent and when full, who may read and change it, and what an update does to a
-- server that already holds more than forty. Every number is counted from what the database holds at the start. Rolled back.
begin;
select plan(51);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8487-%s', lpad(n::text, 12, '0'))::uuid
$f$;
-- a statement as person n, with the second factor unless p_aal says otherwise: its answer, or ERR, the code and the detail
create or replace function pg_temp.as_user(n int, p_sql text, p_aal text default 'aal2') returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', p_aal)::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := btrim('ERR ' || sqlstate || ' ' || coalesce(nullif(d, ''), sqlerrm));
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
-- one creation as the app sends it: person n, the key, with or without its test copy
create or replace function pg_temp.create_as(n int, p_key int, p_twin boolean) returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.create_workspace_once(%L, %L, ''FR'', ''EUR'', ''Europe/Paris'', ''dev'', %L, ''{"environmentPairs": true}'')::text',
                                   pg_temp.u(p_key), 'Room ' || p_key, p_twin))
$f$;
-- businesses, a business and its test copy as one
create or replace function pg_temp.businesses() returns int language sql as $f$
  select count(distinct coalesce(pair_id, id))::int from public.workspaces
$f$;
-- everything a creation writes first, to see that a refused one leaves nothing
create or replace function pg_temp.rows_written() returns text language sql as $f$
  select concat_ws(' ', (select count(*) from public.workspaces), (select count(*) from public.members),
                   (select count(*) from public.workspace_creation_requests))
$f$;
-- the number of businesses the server takes and whether it takes new ones, stated without the operator
create or replace function pg_temp.takes(p_limit int, p_new text default 'open') returns void language sql as $f$
  select public.store_setting(null, 'instance.max_businesses', to_jsonb(p_limit), 'test', null);
  select public.store_setting(null, 'instance.new_businesses', to_jsonb(p_new), 'test', null);
$f$;
-- the capacity as the operator (person 9) reads it
create or replace function pg_temp.capacity() returns jsonb language sql as $f$
  select pg_temp.as_user(9, 'select public.instance_capacity_v1()::text')::jsonb
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'room-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 9) n;
do $do$ begin perform set_config('t.base', pg_temp.businesses()::text, true); end $do$;
create or replace function pg_temp.base() returns int language sql as $f$ select current_setting('t.base')::int $f$;

-- 1-2. what the settings say before anybody changes them
select is((select default_value from public.setting_definitions where key = 'instance.max_businesses'), '50'::jsonb, 'a server takes 50 businesses');
select is((select default_value from public.setting_definitions where key = 'instance.new_businesses'), '"open"'::jsonb, 'and is open');

-- 3-10. room for two
do $do$ begin perform pg_temp.takes(pg_temp.base() + 2); end $do$;
select is(pg_temp.as_user(1, 'select public.workspace_creation_open_v1()'), 'open', 'there is room, and a person is told so');
do $do$ begin perform set_config('t.first', pg_temp.create_as(1, 101, false), true); end $do$;
select ok(current_setting('t.first') ~ '^[0-9a-f-]{36}$', 'the first business is created');
do $do$ begin perform set_config('t.second', pg_temp.create_as(2, 102, true), true); end $do$;
select ok(current_setting('t.second') ~ '^[0-9a-f-]{36}$', 'the second takes the last place');
select is((select count(*)::int from public.workspaces a join public.workspaces b on b.pair_id = a.pair_id where a.id::text = current_setting('t.second')),
  2, 'and its test copy passes');
do $do$ begin perform set_config('t.rows', pg_temp.rows_written(), true); end $do$;
select is(pg_temp.create_as(3, 103, true), 'ERR DKR05 {"reason": "full"}', 'the third is refused: the server is full');
select is(pg_temp.create_as(3, 104, false), 'ERR DKR05 {"reason": "full"}', 'without a test copy as well');
select is(pg_temp.rows_written(), current_setting('t.rows'), 'and nothing of it is written');
select is(pg_temp.as_user(3, 'select public.workspace_creation_open_v1()'), 'full', 'who asks is told before typing');
-- 11-14. a full server still answers what was made, and completes a pair
select is(pg_temp.create_as(2, 102, true), current_setting('t.second'), 'a creation repeated with its key answers with its business');
select is(pg_temp.rows_written(), current_setting('t.rows'), 'and makes nothing new');
select ok(pg_temp.as_user(1, format('select public.create_workspace_twin(%L)::text', current_setting('t.first'))) ~ '^[0-9a-f-]{36}$',
  'the test copy of the first can be made later, on the full server');
select is(pg_temp.businesses(), pg_temp.base() + 2, 'a pair counts as one business');
-- 15-16. nobody signed in: a restore, the server's own jobs
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by)
values (pg_temp.u(201), 'Restored', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(4));
select is(pg_temp.businesses(), pg_temp.base() + 3, 'a restore writes a business on a full server');
select is(pg_temp.create_as(3, 105, false), 'ERR DKR05 {"reason": "full"}', 'a person is still refused');

-- 17-24. closed, and open again, by the operator
insert into public.platform_admins (user_id) values (pg_temp.u(9));
select is(pg_temp.as_user(9, format('select public.instance_capacity_set_v1(%s, ''closed'') ->> ''new_businesses''', pg_temp.base() + 20)), 'closed',
  'the operator closes the server');
select is(pg_temp.as_user(3, 'select public.workspace_creation_open_v1()'), 'closed', 'who asks is told that it is closed');
select is(pg_temp.create_as(3, 106, true), 'ERR DKR05 {"reason": "closed"}', 'no business is taken while it is closed, whatever room there is');
select is(pg_temp.as_user(9, format('select public.instance_capacity_set_v1(%s, ''open'') ->> ''new_businesses''', pg_temp.base() + 20)), 'open',
  'the operator opens it again');
select ok(pg_temp.create_as(3, 106, true) ~ '^[0-9a-f-]{36}$', 'the same creation, sent again, is made');
select is(pg_temp.as_user(9, 'select public.instance_capacity_set_v1(1, ''open'') ->> ''limit'''), '1', 'a number below what is there is taken');
select is(pg_temp.businesses(), pg_temp.base() + 4, 'every business that is there stays');
select is(pg_temp.create_as(4, 107, false), 'ERR DKR05 {"reason": "full"}', 'only new ones are stopped');

-- 25-33. who may do what
select ok(pg_temp.as_user(3, 'select public.instance_capacity_v1()::text') like 'ERR %only the instance operator%', 'a person who is no operator reads no figures');
select ok(pg_temp.as_user(3, 'select public.instance_capacity_set_v1(50, ''open'')::text') like 'ERR %only the instance operator%', 'and changes nothing');
select ok(pg_temp.as_user(9, 'select public.instance_capacity_set_v1(50, ''open'')::text', 'aal1') like 'ERR %second factor%', 'the operator changes it with the second factor only');
select is(pg_temp.as_user(9, 'select public.instance_capacity_v1() ->> ''limit''', 'aal1'), '1', 'and reads it without; nothing was changed');
select ok(not has_function_privilege('anon', f, 'execute'), 'nobody signed out calls ' || f)
  from unnest(array['public.instance_capacity_v1()', 'public.instance_capacity_set_v1(integer, text)', 'public.workspace_creation_open_v1()']) f;
select ok(not has_function_privilege('authenticated', 'public.instance_business_count()', 'execute')
          and not has_function_privilege('authenticated', 'public.workspaces_room_here()', 'execute'), 'no person counts the businesses');
select ok(pg_temp.as_user(9, 'select public.set_setting(null, ''instance.max_businesses'', ''60'', '''')::text') like 'ERR %guardrail%',
  'there is no way around the second factor by the other settings');
-- 34-37. what is no answer
select is(pg_temp.as_user(9, 'select public.instance_capacity_set_v1(0, ''open'')::text'), 'ERR DKS02 {"reason": "limit"}', 'no room at all is not a number');
select is(pg_temp.as_user(9, 'select public.instance_capacity_set_v1(501, ''open'')::text'), 'ERR DKS02 {"reason": "limit"}', 'nor is more than 500');
select is(pg_temp.as_user(9, 'select public.instance_capacity_set_v1(null, ''open'')::text'), 'ERR DKS02 {"reason": "limit"}', 'nor nothing');
select is(pg_temp.as_user(9, 'select public.instance_capacity_set_v1(50, ''maybe'')::text'), 'ERR DKS02 {"reason": "new_businesses"}', 'open or closed, nothing else');

-- 38-40. what the operator reads: figures, no business
select is((select string_agg(k, ',' order by k collate "C") from jsonb_object_keys(pg_temp.capacity()) k),
  'businesses,database_bytes,limit,limit_max,limit_min,new_businesses,people,tables', 'these figures and no other');
select is((pg_temp.capacity() ->> 'businesses')::int, pg_temp.businesses(), 'as many businesses as there are');
select ok((select count(*) = 10 and bool_and(to_regclass('public.' || (t ->> 'name')) is not null and (t ->> 'bytes')::bigint > 0)
                  and array_agg((t ->> 'bytes')::bigint order by n) = array_agg((t ->> 'bytes')::bigint order by (t ->> 'bytes')::bigint desc)
             from jsonb_array_elements(pg_temp.capacity() -> 'tables') with ordinality x(t, n)), 'and the ten largest tables, the largest first');

-- 41-47. the notice: the number is set so that the next business brings the server to 80 percent, the one after it is the last
insert into public.instance_delegates (user_id, status) values (pg_temp.u(8), 'active');
delete from public.instance_notices;
create or replace function pg_temp.notices(n int) returns text language sql as $f$
  select coalesce(string_agg(kind || ' ' || (payload ->> 'businesses') || '/' || (payload ->> 'limit'), ', ' order by kind collate "C" desc, subject collate "C"), '')
    from public.instance_notices where user_id = pg_temp.u(n)
$f$;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by)
select pg_temp.u(300 + n), 'Filler', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(4) from generate_series(1, greatest(0, 7 - pg_temp.businesses())) n;
delete from public.instance_notices;
-- seven or more are there: five for each four, so that one more reaches 80 percent and one more after it does not fill it
do $do$ begin perform set_config('t.limit', ((pg_temp.businesses() + 1) * 5 / 4)::text, true); end $do$;
do $do$ begin perform pg_temp.takes(current_setting('t.limit')::int); end $do$;
select is(pg_temp.notices(9), '', 'below 80 percent nobody is told anything');
select ok(pg_temp.create_as(5, 108, true) ~ '^[0-9a-f-]{36}$', 'a business and its test copy bring the server to 80 percent');
select is(pg_temp.notices(9), format('instance_businesses_nearly_full %s/%s', pg_temp.businesses(), current_setting('t.limit')), 'the operator gets one notice');
select is(pg_temp.notices(8), pg_temp.notices(9), 'and so does each delegate');
select is((select pg_temp.create_as(5, 109, false) ~ '^[0-9a-f-]{36}$' and count(*) = 1 from public.instance_notices where user_id = pg_temp.u(9)), true,
  'the next business brings no second one');
do $do$ begin perform pg_temp.takes(pg_temp.businesses() + 1); perform pg_temp.create_as(5, 110, false); end $do$;
select ok(pg_temp.notices(9) like format('%%instance_businesses_full %1$s/%1$s', pg_temp.businesses()), 'the one that fills it brings the other');
do $do$ begin perform pg_temp.takes(pg_temp.businesses() + 1); perform pg_temp.create_as(5, 111, false); end $do$;
select is((select count(*)::int from public.instance_notices where user_id = pg_temp.u(9) and kind = 'instance_businesses_full'), 2,
  'filled again after the number was raised, the operator is told again');

-- 48-49. a notice that cannot be written does not stop the business
create or replace function pg_temp.no_notice() returns trigger language plpgsql as $f$ begin raise exception 'no notice'; end $f$;
create trigger no_notice before insert on public.instance_notices for each row execute function pg_temp.no_notice();
do $do$ begin perform pg_temp.takes(pg_temp.businesses() + 1); end $do$;
select ok(pg_temp.create_as(5, 112, false) ~ '^[0-9a-f-]{36}$', 'the business is created although its notice fails');
select is(pg_temp.as_user(5, 'select public.workspace_creation_open_v1()'), 'full', 'and the server is full');
drop trigger no_notice on public.instance_notices;

-- 50-51. the update on a server that already holds more than forty
delete from public.setting_values where key = 'instance.max_businesses';
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by)
select pg_temp.u(400 + n), 'Forty', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(4) from generate_series(1, greatest(0, 41 - pg_temp.businesses())) n;
-- BEGIN UPGRADE 1487_room_for_businesses.sql
do $do$
declare
  v_there integer := public.instance_business_count();
begin
  if v_there > 40 then
    perform public.store_setting(null, 'instance.max_businesses', to_jsonb(least(v_there + 10, 500)),
      'This server already held ' || v_there || ' businesses when the number was introduced.', null);
  end if;
end $do$;
-- END UPGRADE
select is(public.setting_value(null, 'instance.max_businesses'), to_jsonb(least(pg_temp.businesses() + 10, 500)), 'a server with more than forty starts with ten more than it has');
select ok(pg_temp.create_as(6, 113, true) ~ '^[0-9a-f-]{36}$', 'and goes on taking new ones');

select * from finish();
rollback;
