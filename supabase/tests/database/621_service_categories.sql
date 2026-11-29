-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4529 (1018): the categories a service is listed under are the business's own records. The owner adds, renames, orders and retires
-- them with the right and the feature, a plain member cannot; a name is kept once among the active ones; a service names a category
-- by its identity (create_service_v1, or its column) and its text is the label the category has now; a category that is not the
-- business's, or a retired one, is DKX04; a retired one stays on the services that hold it; a rename follows into their text; a
-- writer that names the label gets the record of it, made where there is none; a category is never deleted and its code never
-- moves. Rolled back.
begin;
select plan(24);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00004529' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  return coalesce(v, 'null');
end $f$;
-- a statement as the database owner: its refusal as `ERR sqlstate detail`
create function pg_temp.try(p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  return coalesce(v, 'null');
end $f$;
create function pg_temp.save(p_user int, p_ws int, p_body jsonb) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.service_category_save_v1(%L, gen_random_uuid(), %L::jsonb)::text', pg_temp.u(p_ws), p_body))
$f$;
create function pg_temp.create_service(p_user int, p_ws int, p_body jsonb) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.create_service_v1(%L, gen_random_uuid(), %L::jsonb)::text', pg_temp.u(p_ws), p_body))
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'svccat' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Categories 4529', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"services": true, "serviceCategories": true}'),
  (pg_temp.u(102), 'Other 4529', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"services": true, "serviceCategories": true}'),
  (pg_temp.u(103), 'Off 4529', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"services": true, "serviceCategories": false}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(102), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(103), pg_temp.u(1), true, true, 'active', '2026-01-01');

-- ── the owner keeps the list ──
select set_config('c.a', pg_temp.save(1, 101, '{"label": "Massages", "sort_order": 20}'), false);
select ok(current_setting('c.a') like '{%', 'the owner adds a category: ' || current_setting('c.a'));
select is(pg_temp.save(2, 101, '{"label": "Rooms"}'), 'ERR DKN01', 'a plain member cannot');
select is(pg_temp.save(1, 103, '{"label": "Rooms"}'), 'ERR DKN01', 'nor can anyone while the feature is off');
select is(pg_temp.save(1, 101, '{"label": " massages "}'), 'ERR DKX04 label_taken', 'a name is kept once among the active ones');
select is(pg_temp.save(1, 101, '{"label": ""}'), 'ERR DKX04 label_required', 'a category has a name');
select is(pg_temp.save(1, 101, jsonb_build_object('label', repeat('x', 41))), 'ERR DKX04 label_too_long', 'of at most forty characters, as the text it replaces');
select set_config('c.b', pg_temp.save(1, 102, '{"label": "Elsewhere"}'), false);

-- ── a service names a category by its identity ──
select set_config('s.a', pg_temp.create_service(1, 101, jsonb_build_object('name', 'Deep tissue', 'price_cents', 6000, 'category_id', current_setting('c.a')::jsonb ->> 'id')), false);
select is(current_setting('s.a')::jsonb ->> 'category', 'Massages', 'a service created under a category reads its label');
select is((select category_id::text from public.services where id = (current_setting('s.a')::jsonb ->> 'id')::uuid), current_setting('c.a')::jsonb ->> 'id',
  'and holds its identity');
select is(pg_temp.create_service(1, 101, jsonb_build_object('name', 'Ghost', 'price_cents', 1, 'category_id', gen_random_uuid())), 'ERR DKX04 service_category_unknown',
  'an unknown category is refused');
select is(pg_temp.create_service(1, 101, jsonb_build_object('name', 'Foreign', 'price_cents', 1, 'category_id', current_setting('c.b')::jsonb ->> 'id')), 'ERR DKX04 service_category_unknown',
  'so is a category of another business');
select is((select count(*)::int from public.services where workspace_id = pg_temp.u(101)), 1, 'and no service is made by a refusal');

-- ── a rename follows, a retirement keeps ──
select pg_temp.save(1, 101, format('{"id": "%s", "label": "Body work"}', current_setting('c.a')::jsonb ->> 'id')::jsonb);
select is((select category from public.services where id = (current_setting('s.a')::jsonb ->> 'id')::uuid), 'Body work', 'a rename rewrites the text of the services that hold the category');
select ok(pg_temp.run_as(1, format('select public.service_category_retire_v1(%L, gen_random_uuid(), %L, true)::text', pg_temp.u(101), current_setting('c.a')::jsonb ->> 'id')) like '{%', 'the owner retires it');
select is((select category || '|' || (category_id is not null)::text from public.services where id = (current_setting('s.a')::jsonb ->> 'id')::uuid), 'Body work|true',
  'a retired category stays on the service that holds it');
select is(pg_temp.create_service(1, 101, jsonb_build_object('name', 'Late', 'price_cents', 1, 'category_id', current_setting('c.a')::jsonb ->> 'id')), 'ERR DKX04 service_category_unknown',
  'and is not offered to another service');
select is(pg_temp.try(format('update public.services set name = ''Deep tissue 90'' where id = %L returning name', (current_setting('s.a')::jsonb ->> 'id'))), 'Deep tissue 90',
  'the service that holds it is edited on');
select ok(pg_temp.run_as(1, format('select public.service_category_retire_v1(%L, gen_random_uuid(), %L, false)::text', pg_temp.u(101), current_setting('c.a')::jsonb ->> 'id')) like '{%', 'and the category is brought back');

-- ── a writer that names only the label (compatibility): it picks, it never makes ──
select pg_temp.save(1, 101, '{"label": "Rooms"}');
select is(pg_temp.try(format('update public.services set category = %L where id = %L returning category', ' ROOMS ', (current_setting('s.a')::jsonb ->> 'id'))), 'Rooms',
  'a service given the text of a category takes that category, whatever the case');
select is(pg_temp.try(format('update public.services set category = %L where id = %L returning category', 'Nowhere', (current_setting('s.a')::jsonb ->> 'id'))), 'ERR DKX04 service_category_unknown',
  'a text that names no category is refused, and no category is made of it');
select is((select count(*)::int from public.service_categories where workspace_id = pg_temp.u(101)), 2, 'so the business still has its two categories');
select is(pg_temp.try(format('update public.services set workspace_id = %L where id = %L', pg_temp.u(102), (current_setting('s.a')::jsonb ->> 'id'))), 'ERR DKX04 service_category_unknown',
  'a service moved to another business cannot keep the category of the first');
select is(pg_temp.try(format('update public.services set category_id = null where id = %L returning coalesce(category, ''none'')', (current_setting('s.a')::jsonb ->> 'id'))), 'none',
  'clearing the category clears its text');

-- ── a category is never deleted, its code never moves ──
select is(pg_temp.try(format('delete from public.service_categories where id = %L', current_setting('c.a')::jsonb ->> 'id')), 'ERR DKX04 category_fixed', 'a category is retired, never deleted');
select is(pg_temp.try(format('update public.service_categories set code = ''other'' where id = %L', current_setting('c.a')::jsonb ->> 'id')), 'ERR DKX04 category_fixed', 'and its code never moves');

select * from finish();
rollback;
