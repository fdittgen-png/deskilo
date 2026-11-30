-- SPDX-License-Identifier: AGPL-3.0-or-later
-- who_can_access_me (1034): an ordinary member asks which other members can reach their data. The profile list names the business's
-- active owners, co-owners and admins other than the caller, the same members as the finances and members_admin lists; a paused admin, a
-- customer-only row and the caller are not in it. An owner asking is not in their own lists. Rolled back.
begin;
select plan(5);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', format('wcam-%s@deskilo.test', n), '', now(), now(), now()
  from generate_series(6401, 6405) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(6400), 'Who can access me', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(6401), '{}', '{}');

-- the owner (the creator's row, if the workspace did not make one), an admin, a co-owner, a paused admin, the member who asks, a customer
insert into public.members (workspace_id, user_id, status, is_owner)
select pg_temp.u(6400), pg_temp.u(6401), 'active', true
 where not exists (select 1 from public.members where workspace_id = pg_temp.u(6400) and user_id = pg_temp.u(6401));
update public.members set is_owner = true, status = 'active' where workspace_id = pg_temp.u(6400) and user_id = pg_temp.u(6401);
insert into public.members (workspace_id, user_id, status, is_admin) values (pg_temp.u(6400), pg_temp.u(6402), 'active', true);
insert into public.members (workspace_id, user_id, status, co_owner) values (pg_temp.u(6400), pg_temp.u(6403), 'active', 'active');
insert into public.members (workspace_id, user_id, status, is_admin) values (pg_temp.u(6400), pg_temp.u(6404), 'paused', true);
insert into public.members (workspace_id, user_id, status) values (pg_temp.u(6400), pg_temp.u(6405), 'active');
insert into public.members (workspace_id, user_id, status) values (pg_temp.u(6400), null, 'customer');

create function pg_temp.ids(p_users uuid[]) returns jsonb language sql stable as $f$
  select coalesce(jsonb_agg(m.id order by m.id), '[]'::jsonb) from public.members m
   where m.workspace_id = pg_temp.u(6400) and m.user_id = any (p_users)
$f$;
create function pg_temp.sorted(p jsonb) returns jsonb language sql immutable as $f$
  select coalesce(jsonb_agg(e order by e), '[]'::jsonb) from jsonb_array_elements(p) e
$f$;
create function pg_temp.ask_as(p_user uuid) returns jsonb language plpgsql as $f$
declare v jsonb;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  set local role authenticated;
  v := public.who_can_access_me(pg_temp.u(6400));
  reset role;
  return v;
end
$f$;
grant execute on all functions in schema pg_temp to authenticated;

select set_config('t.member', pg_temp.ask_as(pg_temp.u(6405))::text, true);
select set_config('t.owner', pg_temp.ask_as(pg_temp.u(6401))::text, true);

select is(pg_temp.sorted(current_setting('t.member')::jsonb -> 'profile'), pg_temp.ids(array[pg_temp.u(6401), pg_temp.u(6402), pg_temp.u(6403)]),
  'an ordinary member''s profile list names the active owner, admin and co-owner');
select is(pg_temp.sorted(current_setting('t.member')::jsonb -> 'profile'), pg_temp.sorted(current_setting('t.member')::jsonb -> 'members_admin'),
  'the profile list names the same members as members_admin');
select ok(not (current_setting('t.member')::jsonb -> 'profile') @> pg_temp.ids(array[pg_temp.u(6404)]),
  'a paused admin is not in the profile list');
select ok(not exists (select 1 from jsonb_array_elements_text(current_setting('t.member')::jsonb -> 'profile') e
                       join public.members m on m.id = e::uuid where m.status = 'customer' or m.user_id = pg_temp.u(6405)),
  'neither a customer-only row nor the caller is in the profile list');
select is(pg_temp.sorted(current_setting('t.owner')::jsonb -> 'profile'), pg_temp.ids(array[pg_temp.u(6402), pg_temp.u(6403)]),
  'the owner asking sees the admin and the co-owner, not themself');

select * from finish();
rollback;
