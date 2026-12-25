-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- The change time of a record is never older than its last one (system_columns_stamp). A save whose transaction started
-- before the record was created is played by a record from five seconds after the start of this transaction.
begin;
select plan(7);

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('00000000-0000-4000-8000-000000001395', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
        'order@deskilo.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by)
values ('00000000-0000-4000-8000-000000011395', 'Order', 'DE', 'EUR', 'Europe/Berlin', '00000000-0000-4000-8000-000000001395');
insert into public.suppliers (id, workspace_id, supplier_number, name)
values ('00000000-0000-4000-8000-000000021395', '00000000-0000-4000-8000-000000011395', '1', 'New');

create function pg_temp.times() returns timestamptz[] language sql as $$
  select array[created_datetime, modified_datetime] from public.suppliers where id = '00000000-0000-4000-8000-000000021395'
$$;
-- the record as another session left it, without the stamp
create function pg_temp.set_times(p_created timestamptz, p_modified timestamptz) returns void language plpgsql as $$
begin
  set local session_replication_role = replica;
  update public.suppliers set created_datetime = p_created, modified_datetime = p_modified
   where id = '00000000-0000-4000-8000-000000021395';
  set local session_replication_role = origin;
end;
$$;

select is(pg_temp.times(), array[now(), now()], 'a new record is created and changed now');

select pg_temp.set_times(now() + interval '5 seconds', now() + interval '5 seconds');
select lives_ok($$ update public.suppliers set name = 'Waited' where id = '00000000-0000-4000-8000-000000021395' $$,
  'a save whose transaction started before the record was created gets through');
select is((select name from public.suppliers where id = '00000000-0000-4000-8000-000000021395'), 'Waited', 'and is kept');
select is(pg_temp.times(), array[now() + interval '5 seconds', now() + interval '5 seconds'],
  'its change time is the creation time, not before it');

select pg_temp.set_times(now() - interval '1 day', now() + interval '3 seconds');
update public.suppliers set name = 'Second' where id = '00000000-0000-4000-8000-000000021395';
select is(pg_temp.times(), array[now() - interval '1 day', now() + interval '3 seconds'],
  'nor does it go back behind the change another session made meanwhile');

select pg_temp.set_times(now() - interval '2 days', now() - interval '1 day');
update public.suppliers set name = 'Third' where id = '00000000-0000-4000-8000-000000021395';
select is(pg_temp.times(), array[now() - interval '2 days', now()], 'a record from before is changed now');

update public.suppliers set modified_datetime = now() - interval '9 days', created_datetime = now()
 where id = '00000000-0000-4000-8000-000000021395';
select is(pg_temp.times(), array[now() - interval '2 days', now()], 'nobody writes the two times themselves');

select * from finish();
rollback;
