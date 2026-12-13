-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4801 (1157): rooms and practitioners carry a revision that every change moves on. A practitioner saved over the
-- revision it was read at is kept and moves on; saved over an older one it is refused as changed (DKO05) and keeps what the
-- other manager saved; saved with no revision (an older app) it is kept as before. A room's change moves its revision on,
-- and an update naming an older revision writes nothing. Rolled back.
begin;
select plan(10);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00004801' || lpad(n::text, 4, '0'))::uuid;
$$;
insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select pg_temp.u(n),'00000000-0000-0000-0000-000000000000','authenticated','authenticated',
       'revision4801-'||n||'@example.test','',now(),now(),now() from generate_series(1, 1) n;
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,feature_flags) values
 (pg_temp.u(101),'Studio','FR','EUR','Europe/Paris',pg_temp.u(1),'{"services":true,"sessions":true}');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values
 (pg_temp.u(201),pg_temp.u(101),pg_temp.u(1),true,true,'active');
insert into public.session_rooms(id,workspace_id,name,capacity) values (pg_temp.u(301),pg_temp.u(101),'Studio Lumière',12);

create function pg_temp.save(p_id uuid, p_name text, p_revision int) returns uuid language sql as $$
  select public.session_practitioner_save_v1(pg_temp.u(101), p_id, p_name, '', '{}'::uuid[], '[]'::jsonb, p_revision)
$$;
create function pg_temp.revision_of(p_id uuid) returns int language sql as $$
  select revision from public.session_practitioners where id = p_id
$$;
grant execute on all functions in schema pg_temp to authenticated;
create temp table saved(id uuid);
grant all on saved to authenticated;

set local role authenticated;
select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);
insert into saved select pg_temp.save(null, 'Inès', null);
reset role;
select is(pg_temp.revision_of((select id from saved)), 1, 'a new practitioner starts at revision 1');

set local role authenticated;
select pg_temp.save((select id from saved), 'Inès Morel', 1);
reset role;
select is(pg_temp.revision_of((select id from saved)), 2, 'saved over the revision read, it is kept and moves on');

set local role authenticated;
select throws_ok(
  format('select pg_temp.save(%L, %L, 1)', (select id from saved), 'Inès M.'),
  'DKO05', 'the practitioner changed since it was read',
  'saved over an older revision, it is refused as changed');
reset role;
select is((select display_name from public.session_practitioners where id = (select id from saved)), 'Inès Morel',
          'and what the other manager saved stays');
select is(pg_temp.revision_of((select id from saved)), 2, 'and its revision does not move');

set local role authenticated;
select pg_temp.save((select id from saved), 'Inès Morel-Vidal', null);
reset role;
select is(pg_temp.revision_of((select id from saved)), 3, 'saved with no revision (an older app), it is kept as before');

set local role authenticated;
select throws_ok(
  format('select pg_temp.save(%L, %L, 1)', pg_temp.u(999), 'Nobody'),
  'DKO01', 'not a practitioner of this business',
  'a practitioner that does not exist is still unknown, not changed');
reset role;

-- ── a room ──
set local role authenticated;
update public.session_rooms set capacity = 14 where id = pg_temp.u(301) and revision = 1;
reset role;
select is((select revision from public.session_rooms where id = pg_temp.u(301)), 2, 'a room''s change moves its revision on');

set local role authenticated;
update public.session_rooms set capacity = 3 where id = pg_temp.u(301) and revision = 1;
reset role;
select is((select capacity from public.session_rooms where id = pg_temp.u(301)), 14,
          'an update naming an older revision writes nothing');

update public.session_rooms set revision = 99 where id = pg_temp.u(301);
select is((select revision from public.session_rooms where id = pg_temp.u(301)), 3,
          'a revision is never set by hand: the change moves it on by one');

select * from finish();
rollback;
