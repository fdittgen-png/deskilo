-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- 1351 — who may design the documents also keeps their pictures.
--
-- The pictures of the documents stand under `<ws>/report/` of the floor-plans
-- bucket. A person who holds designDocuments through one of the business's own
-- roles adds, replaces and removes them; nobody else but the owner does: not a
-- member, not who only edits the places, not a designer of another business,
-- of a paused or a left membership. A designer gains nothing on the pictures
-- of the plan. Every write runs as `authenticated`.
begin;
select plan(33);

create function pg_temp.id(p text) returns uuid language sql as $$
  select current_setting('deskilo.dp.' || p)::uuid;
$$;

-- Two businesses with an owner each; the first with its designers, a member who
-- edits the places and one without any right; a picture and a plan in place.
create function pg_temp.seed() returns void language plpgsql as $seed$
declare
  v_names text[] := array['owner', 'designer', 'sites', 'plain', 'paused', 'gone', 'other_owner', 'foreign'];
  v_user uuid;
  v_member uuid;
  v_ws uuid;
  v_role uuid;
  n text;
begin
  foreach n in array v_names loop
    v_user := gen_random_uuid();
    insert into auth.users (id, instance_id, aud, role, email, encrypted_password,
                            email_confirmed_at, created_at, updated_at)
    values (v_user, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
            'pictures-' || n || '@deskilo.test', '', now(), now(), now());
    perform set_config('deskilo.dp.' || n, v_user::text, false);
  end loop;
  foreach n in array array['owner', 'other_owner'] loop
    insert into public.workspaces (name, country_code, currency_code, timezone, created_by, feature_flags)
    values ('Pictures ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.id(n), '{"customRoles": true}'::jsonb)
    returning id into v_ws;
    perform set_config('deskilo.dp.ws_' || n, v_ws::text, false);
    insert into public.members (workspace_id, user_id, is_owner, is_admin) values (v_ws, pg_temp.id(n), true, true);
    insert into public.workspace_roles (workspace_id, key, permissions, names)
    values (v_ws, 'design', array['designDocuments'], '{"en": "Design"}'::jsonb),
           (v_ws, 'places', array['manageSites'], '{"en": "Places"}'::jsonb);
  end loop;
  foreach n in array array['designer', 'sites', 'plain', 'paused', 'gone', 'foreign'] loop
    v_ws := pg_temp.id(case when n = 'foreign' then 'ws_other_owner' else 'ws_owner' end);
    insert into public.members (workspace_id, user_id, is_owner, is_admin)
    values (v_ws, pg_temp.id(n), false, false) returning id into v_member;
    perform set_config('deskilo.dp.member_' || n, v_member::text, false);
    if n <> 'plain' then
      select r.id into v_role from public.workspace_roles r
       where r.workspace_id = v_ws and r.key = case when n = 'sites' then 'places' else 'design' end;
      insert into public.workspace_role_members (workspace_id, role_id, member_id) values (v_ws, v_role, v_member);
    end if;
  end loop;
  insert into storage.objects (bucket_id, name)
  values ('floor-plans', pg_temp.id('ws_owner') || '/report/kept.png'),
         ('floor-plans', pg_temp.id('ws_owner') || '/img/plan.png');
end
$seed$;

-- Acts as the person p_who until the next call.
create function pg_temp.act_as(p_who text) returns void language plpgsql as $act$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', pg_temp.id(p_who), 'role', 'authenticated')::text, true);
end
$act$;

-- The statement that adds the file p_file of the first business.
create function pg_temp.adding(p_file text) returns text language sql as $$
  select format($q$ insert into storage.objects (bucket_id, name) values ('floor-plans', %L) $q$,
                pg_temp.id('ws_owner') || '/' || p_file);
$$;

-- How many rows a replacement of p_file reaches: a rule that closes a row
-- hides it and raises nothing.
create function pg_temp.replaced(p_file text) returns integer language plpgsql as $$
declare v_rows integer;
begin
  update storage.objects set metadata = '{"size": 1}'::jsonb
   where bucket_id = 'floor-plans' and name = pg_temp.id('ws_owner') || '/' || p_file;
  get diagnostics v_rows = row_count;
  return v_rows;
end
$$;

-- How many rows a removal of p_file reaches.
create function pg_temp.removed(p_file text) returns integer language plpgsql as $$
declare v_rows integer;
begin
  delete from storage.objects
   where bucket_id = 'floor-plans' and name = pg_temp.id('ws_owner') || '/' || p_file;
  get diagnostics v_rows = row_count;
  return v_rows;
end
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

select pg_temp.seed();
-- The storage service deletes through its own door; this file asks the rules.
select set_config('storage.allow_delete_query', 'true', true);
set local role authenticated;

-- ── who holds designDocuments and is not the owner ─────────────────────
select pg_temp.act_as('designer');
select lives_ok(pg_temp.adding('report/logo.png'), 'a designer adds a picture');
select is(pg_temp.replaced('report/logo.png'), 1, 'replaces it');
select is(pg_temp.replaced('report/kept.png'), 1, 'replaces one that somebody else added');
select is(pg_temp.removed('report/logo.png'), 1, 'and removes a picture');
select throws_ok(pg_temp.adding('img/new.png'), '42501', null, 'a designer without manageSites adds no plan picture');
select throws_ok(pg_temp.adding('background'), '42501', null, 'and no background of a level');
select is(pg_temp.replaced('img/plan.png'), 0, 'replaces no plan picture');
select is(pg_temp.removed('img/plan.png'), 0, 'and removes none');
select throws_ok(format($q$ update storage.objects set name = %L where bucket_id = 'floor-plans' and name = %L $q$,
    pg_temp.id('ws_owner') || '/img/moved.png', pg_temp.id('ws_owner') || '/report/kept.png'),
  '42501', null, 'nor moves a picture out of the folder of the documents');

-- ── a member without the right ─────────────────────────────────────────
select pg_temp.act_as('plain');
select throws_ok(pg_temp.adding('report/plain.png'), '42501', null, 'a member without the right adds no picture');
select is(pg_temp.replaced('report/kept.png'), 0, 'replaces none');
select is(pg_temp.removed('report/kept.png'), 0, 'and removes none');

-- ── who only edits the places ──────────────────────────────────────────
select pg_temp.act_as('sites');
select throws_ok(pg_temp.adding('report/sites.png'), '42501', null, 'who only holds manageSites adds no picture of a document');
select is(pg_temp.replaced('report/kept.png'), 0, 'replaces none');
select is(pg_temp.removed('report/kept.png'), 0, 'removes none');
select is(pg_temp.replaced('img/plan.png'), 1, 'and still replaces a plan picture');

-- ── a designer of another business ─────────────────────────────────────
select pg_temp.act_as('foreign');
select throws_ok(pg_temp.adding('report/foreign.png'), '42501', null, 'a designer of another business adds no picture here');
select is(pg_temp.replaced('report/kept.png'), 0, 'replaces none');
select is(pg_temp.removed('report/kept.png'), 0, 'and removes none');
select lives_ok(format($q$ insert into storage.objects (bucket_id, name) values ('floor-plans', %L) $q$,
    pg_temp.id('ws_other_owner') || '/report/logo.png'),
  'but adds one in their own');

-- ── a designer who is paused, and one who has left ─────────────────────
select pg_temp.act_as('paused');
select lives_ok(pg_temp.adding('report/paused.png'), 'a designer adds a picture before the pause');
select pg_temp.act_as('gone');
select lives_ok(pg_temp.adding('report/gone.png'), 'and one before leaving');
reset role;
update public.members set status = 'paused' where id = pg_temp.id('member_paused');
update public.members set status = 'exited' where id = pg_temp.id('member_gone');
set local role authenticated;
select pg_temp.act_as('paused');
select throws_ok(pg_temp.adding('report/late.png'), '42501', null, 'a paused designer adds no picture');
select is(pg_temp.replaced('report/paused.png'), 0, 'replaces none');
select is(pg_temp.removed('report/paused.png'), 0, 'and removes none, their own included');
select pg_temp.act_as('gone');
select throws_ok(pg_temp.adding('report/late.png'), '42501', null, 'a designer who has left adds no picture');
select is(pg_temp.replaced('report/gone.png'), 0, 'replaces none');
select is(pg_temp.removed('report/gone.png'), 0, 'and removes none, their own included');

-- ── the owner, as before ───────────────────────────────────────────────
select pg_temp.act_as('owner');
select lives_ok(pg_temp.adding('report/owner.png'), 'the owner still adds a picture');
select is(pg_temp.replaced('report/kept.png'), 1, 'replaces one');
select is(pg_temp.removed('report/kept.png'), 1, 'removes one');
select lives_ok(pg_temp.adding('img/owner.png'), 'and adds a plan picture');

reset role;
select is((select count(*)::int from storage.objects where name = pg_temp.id('ws_owner') || '/img/plan.png'), 1,
  'the plan picture is still there after all of it');
select * from finish();
rollback;
