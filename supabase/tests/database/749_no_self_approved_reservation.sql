-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4881 (1149): nobody approves their own request. A member's own reservation awaiting validation is refused when that
-- member answers it; a reservation an administrator made for the member still takes the member's consent; a validator
-- of the business decides the member's own reservation. Rolled back.
begin;
select plan(4);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.as_user(n int) returns void language sql as $f$
  select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true)
$f$;
grant execute on function pg_temp.u(int) to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       format('selfapprove4881-%s@deskilo.test', n), '', now(), now(), now()
  from unnest(array[1, 2, 3]) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by) values
  (pg_temp.u(101), 'No self approval 4881', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1));
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active');
-- the member's own reservation, and one the administrator made for the member, both awaiting a decision
insert into public.events (id, workspace_id, type, action, actor_member_id, subject_member_id, status) values
  (pg_temp.u(301), pg_temp.u(101), 'reservation', 'created', pg_temp.u(203), pg_temp.u(203), 'pending'),
  (pg_temp.u(302), pg_temp.u(101), 'reservation', 'created', pg_temp.u(202), pg_temp.u(203), 'pending');

select pg_temp.as_user(3);
set local role authenticated;
select throws_ok($$ select public.respond_to_event(pg_temp.u(301), true) $$, null,
                 'you are not an eligible validator for this event',
                 'a member does not approve their own reservation');
select lives_ok($$ select public.respond_to_event(pg_temp.u(302), true) $$,
                'a reservation an administrator made for the member takes the member''s consent');
reset role;

select pg_temp.as_user(2);
set local role authenticated;
select lives_ok($$ select public.respond_to_event(pg_temp.u(301), true) $$,
                'a validator of the business decides the member''s own reservation');
reset role;
select is((select count(*)::int from public.event_decisions
            where event_id = pg_temp.u(301) and member_id = pg_temp.u(203)), 0,
          'and the member left no decision on their own request');

select * from finish();
rollback;
