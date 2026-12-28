-- SPDX-License-Identifier: AGPL-3.0-or-later
-- How many customers are read to say whether a person is here already, in a business of 250 customers whose tables count as
-- empty. The rows are counted, not the time: a slow machine changes nothing.
begin;
select plan(5);

create function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-1481%s', lpad(n::text, 8, '0'))::uuid $f$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'reads@deskilo.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags)
values (pg_temp.u(101), 'Reads', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'dev', '{"invoicing": true, "billingCustomers": true}');

-- 250 customers, and a file of 100 lines that names one of them. Written once and taken back before they stay: the tables then
-- hold pages and are counted with no row in them.
create function pg_temp.fill() returns void language sql as $f$
  insert into public.members (id, workspace_id, status, origin, managed_name)
  select pg_temp.u(1000 + n), pg_temp.u(101), 'customer', 'delegated', '' from generate_series(1, 250) n;
  insert into public.billing_parties (member_id, workspace_id, first_name, last_name, company, country_code)
  select pg_temp.u(1000 + n), pg_temp.u(101), '', '', 'Customer ' || n, 'FR' from generate_series(1, 250) n;
  insert into public.take_on_batches (id, workspace_id, kind, file_name, sha256)
  values (pg_temp.u(500), pg_temp.u(101), 'customers', 'file.csv', repeat('a', 64));
  insert into public.take_on_rows (id, batch_id, workspace_id, line, key, data)
  select pg_temp.u(600 + n), pg_temp.u(500), pg_temp.u(101), n, 'K' || n, jsonb_build_object('company', case when n = 9 then 'customer-7' else 'New ' || n end)
    from generate_series(1, 100) n;
$f$;
savepoint filled;
do $s$ begin perform pg_temp.fill(); end $s$;
rollback to savepoint filled;
analyze public.members, public.billing_parties, public.take_on_rows;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active');
select is((select string_agg(relname || ' ' || reltuples || ' ' || (relpages > 0), ', ' order by relname collate "C") from pg_class
            where oid in ('public.members'::regclass, 'public.billing_parties'::regclass, 'public.take_on_rows'::regclass)),
  'billing_parties 0 true, members 0 true, take_on_rows 0 true', 'the server believes that there are no customers, and that the tables have pages');
do $s$ begin perform pg_temp.fill(); end $s$;

-- the rows of a table read so far in this transaction, by whatever way
create function pg_temp.read(p_table regclass) returns bigint language sql volatile as $f$
  select coalesce(pg_stat_get_xact_tuples_returned(p_table), 0)
       + coalesce((select sum(pg_stat_get_xact_tuples_returned(i.indexrelid)) from pg_index i where i.indrelid = p_table), 0)::bigint $f$;
-- What [p_sql] answers when it is asked the ninth time, as for a line in the middle of a file (the server keeps one plan for all
-- of them after some questions), and whether it read fewer rows of the customers than [p_most]
create function pg_temp.asked(p_sql text, p_most int) returns text language plpgsql as $f$
declare v text; v_from bigint;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  for i in 1..8 loop execute p_sql into v; end loop;
  v_from := pg_temp.read('public.billing_parties');
  execute p_sql into v;
  v_from := pg_temp.read('public.billing_parties') - v_from;
  return v || case when v_from <= p_most then ', few read' else ', read ' || v_from end;
end $f$;

-- An index looks expensive now, as it does when many entries wait to be sorted into it: only a search that does not depend on
-- the estimate stays with it. Without this the test would depend on what the tests before it left in the tables.
set local enable_seqscan = on;
set local random_page_cost = 1000;
select is(pg_temp.asked(format($q$select jsonb_array_length(public.same_person_hits(%L, '{"company": "Nobody has this name"}') -> 'hits')::text$q$, pg_temp.u(101)), 50),
  '0, few read', 'a name nobody has is answered without reading the 250 customers');
select is((select h ->> 'name' from jsonb_array_elements(public.same_person_hits(pg_temp.u(101), '{"company": "Customer 7"}') -> 'hits') h),
  'Customer 7', 'and the one customer who has a name is found');

select is(pg_temp.asked(format($q$select count(*) || ' ' || min(a.id::text) || ' ' || (min(a.remarks::text)::jsonb #>> '{0,record_id}')
    from public.take_on_written_alike(%L, 'customers', array(select id from public.take_on_rows where batch_id = %L), '{}') a$q$, pg_temp.u(101), pg_temp.u(500)), 1500),
  '1 ' || pg_temp.u(609) || ' ' || pg_temp.u(1007) || ', few read', 'the names of a file of 100 lines are compared with customers who are read once');
select is((select count(*)::int from public.billing_parties where workspace_id = pg_temp.u(101)), 250, 'with 250 customers there');

select * from finish();
rollback;
