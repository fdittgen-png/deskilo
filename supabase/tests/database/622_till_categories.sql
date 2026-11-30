-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4530 (1019): a business's till categories are records: every member reads them and no one writes the table; who
-- configures the tills adds a category (its code made from its name), renames it, orders it and archives it, where till
-- categories are on; a group's or an item's till category is an active category of the business, whatever door writes
-- it, and one stored before stays; an item shows its own category at the till, else its group's. Rolled back.
begin;
select plan(17);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.run_as(p_user uuid, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
create or replace function pg_temp.err(p_sql text) returns text language plpgsql as $f$
declare d text;
begin
  execute p_sql;
  return 'ok';
exception when others then
  get stacked diagnostics d = pg_exception_detail;
  return 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
end
$f$;
-- [p_user] writes a category of the business [p_ws]; answers its code
create or replace function pg_temp.save(p_user int, p_ws int, p_code text, p_name text, p_archived boolean default null)
returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.till_category_save_v1(%L, %L, %L, null, %L) ->> ''code''',
    pg_temp.u(p_ws), p_code, p_name, p_archived))
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'tcat-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Categories on', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "tillCategories": true}'),
  (pg_temp.u(102), 'Categories off', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "tillCategories": false}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active'),
  (pg_temp.u(203), pg_temp.u(102), pg_temp.u(1), true, true, 'active');

-- ── the list ──
select is(pg_temp.save(1, 101, null, 'Hot drinks'), 'hot_drinks', 'a new category gets its code from its name');
select is(pg_temp.save(1, 101, null, 'Hot-drinks!'), 'hot_drinks_2', 'a code the business already has gets a number');
select is(pg_temp.save(1, 101, null, 'hot drinks'), 'ERR DKL13 {"reason": "category_name_taken"}',
  'another active category of the same name, whatever the case, is refused');
select is(pg_temp.save(1, 101, null, '  '), 'ERR DKL13 {"reason": "category_name"}', 'a category has a name');
select is(pg_temp.save(1, 101, 'hot_drinks', 'Hot drinks and tea'), 'hot_drinks', 'a rename keeps the code');
select is(pg_temp.save(1, 101, 'nope', 'Nope'), 'ERR DKG04 {"reason": "till_category"}', 'a code the business has not is refused');
select is(pg_temp.save(2, 101, null, 'Snacks'), 'ERR DKN01', 'a member who does not configure the tills is refused');
select is(pg_temp.save(1, 102, null, 'Snacks'), 'ERR DKN01', 'where till categories are off, the list is not written');
select is(pg_temp.run_as(pg_temp.u(2), format('select count(*)::text from public.till_categories where workspace_id = %L', pg_temp.u(101))),
  '2', 'every member reads the list');
select is(pg_temp.run_as(pg_temp.u(1), format('insert into public.till_categories (workspace_id, code, name) values (%L, ''x'', ''X'') returning code', pg_temp.u(101))),
  'ERR 42501', 'no client writes the table');

-- ── a group's and an item's category, whatever door writes it ──
insert into public.item_groups (id, workspace_id, name, till_category) values (pg_temp.u(301), pg_temp.u(101), 'Drinks', 'hot_drinks');
insert into public.services (id, workspace_id, name, group_id) values (pg_temp.u(401), pg_temp.u(101), 'Espresso', pg_temp.u(301));
insert into public.services (id, workspace_id, name, till_category) values (pg_temp.u(402), pg_temp.u(101), 'Tea', 'hot_drinks_2');
-- a group of the business 102, with a category of its own
insert into public.till_categories (workspace_id, code, name) values (pg_temp.u(102), 'pastries', 'Pastries');
insert into public.item_groups (id, workspace_id, name, till_category) values (pg_temp.u(302), pg_temp.u(102), 'Bakery', 'pastries');
select is((select public.till_category_in_force(s) from public.services s where s.id = pg_temp.u(401)), 'hot_drinks',
  'an item without a category of its own shows its group''s');
select is(pg_temp.run_as(pg_temp.u(2), format(
    'select coalesce(public.till_category_in_force(jsonb_populate_record(null::public.services, jsonb_build_object(''id'', %L, ''workspace_id'', %L, ''group_id'', %L))), ''none'')',
    pg_temp.u(499), pg_temp.u(101), pg_temp.u(302))),
  'none', 'the reader runs with the caller''s rights: a group the caller does not read gives no category');
select is(pg_temp.err(format('update public.services set till_category = ''snacks'' where id = %L', pg_temp.u(401))),
  'ERR DKG04 {"reason": "till_category"}', 'a category the business has not is refused on a direct write of an item');
select is(pg_temp.err(format('update public.item_groups set till_category = ''hot_drinks'' where id = %L', pg_temp.u(301))),
  'ok', 'a group keeping its category is written');
select is(pg_temp.save(1, 101, 'hot_drinks_2', 'Hot-drinks!', true), 'hot_drinks_2', 'a category is archived');
select is(pg_temp.err(format('update public.services set name = ''Green tea'' where id = %L', pg_temp.u(402))),
  'ok', 'an item keeps an archived category it held');
select is(pg_temp.err(format('update public.services set till_category = ''hot_drinks_2'' where id = %L', pg_temp.u(401))),
  'ERR DKG04 {"reason": "till_category"}', 'an archived category is not given again');

select * from finish();
rollback;
