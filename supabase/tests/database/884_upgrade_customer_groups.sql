-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The members and customers of a business from before the customer groups go through 1281's own upgrade: a member at
-- work, one that paused, one that left, a customer, a customer met once and a customer of another business. Each row
-- keeps everything it said and is in no group; then a customer is put in a group of its own business and in no other,
-- and a member in none.
-- The blocks between the UPGRADE markers are 1281's own text. Rolled back.
--
-- The rows from before are written with the ordinary triggers off, their company and their person set by hand, as a restore writes them:
-- this file writes them, changes the table's shape and updates them in one transaction, which no installation does.
begin;
select plan(8);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00507501' || lpad(n::text, 4, '0'))::uuid;
$$;

-- the shape before 1281: the column takes its index and its two constraints with it
drop trigger members_customer_group_rules on public.members;
alter table public.members drop column customer_group_id;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'custgroupup' || n || '@example.test', '', now(), now(), now() from generate_series(1, 4) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by) values
  (pg_temp.u(101), 'Groups upgrade', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1)),
  (pg_temp.u(102), 'Groups elsewhere', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(4));
insert into public.directory_people (id) select pg_temp.u(n) from generate_series(401, 403) n;
set local session_replication_role = replica;
insert into public.members (id, workspace_id, company_id, person_id, user_id, is_owner, is_admin, status, joined_at)
select v.id, v.ws, v.ws, p.person_id, v.account, v.owner, v.owner, v.status, v.joined from (values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, 'active', '2026-01-01'::timestamptz),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, 'paused', '2026-01-02'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, 'exited', '2026-01-03'),
  (pg_temp.u(204), pg_temp.u(102), pg_temp.u(4), true, 'active', '2026-01-04')) v(id, ws, account, owner, status, joined)
  join public.profiles p on p.id = v.account;
insert into public.members (id, workspace_id, company_id, person_id, status, customer_capacity, one_time, joined_at) values
  (pg_temp.u(211), pg_temp.u(101), pg_temp.u(101), pg_temp.u(401), 'customer', 'business', false, '2026-01-05'),
  (pg_temp.u(212), pg_temp.u(101), pg_temp.u(101), pg_temp.u(402), 'customer', null, true, '2026-01-06'),
  (pg_temp.u(213), pg_temp.u(102), pg_temp.u(102), pg_temp.u(403), 'customer', 'consumer', false, '2026-01-07');
set local session_replication_role = origin;
create temp table before_upgrade as
  select m.id, to_jsonb(m) as said from public.members m where m.workspace_id in (pg_temp.u(101), pg_temp.u(102));

-- BEGIN UPGRADE 1281_customer_groups_partial_delivery.sql
alter table public.members
  add column if not exists customer_group_id uuid,
  add constraint members_customer_group_id_fkey
    foreign key (workspace_id, customer_group_id) references public.customer_groups (workspace_id, id),
  add constraint members_group_only_on_customer check (customer_group_id is null or status = 'customer');
-- a compiled form of the stamp function cached earlier in the session rebuilds a row without the new column
alter function public.system_columns_stamp() cost 100;
create index members_customer_group on public.members (workspace_id, customer_group_id) where customer_group_id is not null;
-- END UPGRADE
-- BEGIN UPGRADE 1281_customer_groups_partial_delivery.sql
create trigger members_customer_group_rules
  before update of status, customer_group_id on public.members
  for each row execute function public.members_customer_group_rules();
-- END UPGRADE

select is((select count(*)::int from before_upgrade), 7, 'the seven rows from before are there');
select is((select count(*)::int from before_upgrade b join public.members m using (id)
            where to_jsonb(m) - 'customer_group_id' = b.said), 7, 'and each keeps everything it said');
select is((select count(*)::int from before_upgrade b join public.members m using (id)
            where m.customer_group_id is not null), 0, 'none is in a group');

insert into public.customer_groups (id, workspace_id, code, name) values
  (pg_temp.u(301), pg_temp.u(101), 'RESALE', 'Resellers'),
  (pg_temp.u(302), pg_temp.u(102), 'RESALE', 'Resellers');
select lives_ok(format('update public.members set customer_group_id = %L where id = %L', pg_temp.u(301), pg_temp.u(211)),
  'a customer from before is put in a group of its business');
select is((select customer_group_id from public.members where id = pg_temp.u(211)), pg_temp.u(301), 'and is in it');
select throws_ok(format('update public.members set customer_group_id = %L where id = %L', pg_temp.u(302), pg_temp.u(212)),
  '23503', null, 'a group of another business is refused');
update public.members set customer_group_id = pg_temp.u(301) where id = pg_temp.u(202);
select is((select customer_group_id from public.members where id = pg_temp.u(202)), null::uuid,
  'a member who is no customer is in none');
select is((select to_jsonb(m) - 'customer_group_id' - 'modified_datetime' - 'modified_by_user' from public.members m
            where m.id = pg_temp.u(213)),
  (select said - 'modified_datetime' - 'modified_by_user' from before_upgrade where id = pg_temp.u(213)),
  'the customer of the other business is as it was');

select * from finish();
rollback;
