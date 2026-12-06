-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4642 (1102): a billing customer added by mistake is archived over the revision read, marked archived in the list
-- the pickers read, and taken back the same way; the documents made for it keep naming it. A finance reader does not
-- archive; a member's own billing identity is answered as an unknown id; an old revision is refused. Rolled back.
begin;
select plan(9);

create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00004642' || lpad(n::text, 4, '0'))::uuid;
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'archive4642-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 3) n;
-- 1 the owner, 2 an admin who reads the finances only, 3 a member with a billing identity of their own
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, role_permissions)
values (pg_temp.u(101), 'Archive 4642', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"admin": ["viewFinances"], "member": []}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01');
insert into public.members (id, workspace_id, user_id, status, origin, subscription_pct, overage_policy) values
  (pg_temp.u(204), pg_temp.u(101), null, 'customer', 'delegated', 0, 'blocked');
insert into public.billing_parties (member_id, workspace_id, company) values
  (pg_temp.u(204), pg_temp.u(101), 'Test entry SARL'),
  (pg_temp.u(203), pg_temp.u(101), 'Member Studio');

-- as person n: the text of a scalar, or the refusal's state
create function pg_temp.q(n int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  execute p_sql into v;
  execute 'reset role';
  return coalesce(v, 'null');
exception when sqlstate 'DKN01' or sqlstate 'DKU04' or sqlstate 'DKU05' or sqlstate '42501' then
  execute 'reset role';
  return 'ERR ' || sqlstate;
end $f$;
create function pg_temp.archive(n int, subject int, archived boolean, revision int) returns text language sql as $$
  select pg_temp.q(n, format('select public.billing_customer_archive_v1(%L, %L, %L, %s)::text',
    pg_temp.u(101), pg_temp.u(subject), archived, revision));
$$;
create function pg_temp.archived(subject int) returns text language sql as $$
  select pg_temp.q(1, format($s$select e ->> 'archived' from jsonb_array_elements(public.billing_customers_v1(%L)) e
                               where e ->> 'subject_id' = %L$s$, pg_temp.u(101), pg_temp.u(subject)));
$$;

select is(pg_temp.archived(204), 'false', 'a customer is offered while it is not archived');
select is(pg_temp.archive(2, 204, true, 1), 'ERR DKN01', 'a finance reader does not archive');
select is(pg_temp.archive(1, 204, true, 5), 'ERR DKU05', 'an archive over an old revision is refused');
select is((pg_temp.archive(1, 204, true, 1)::jsonb ->> 'archived'), 'true', 'the owner archives it over the revision read');
select is(pg_temp.archived(204), 'true', 'the list marks it archived');
select is((select count(*)::int from public.billing_parties where member_id = pg_temp.u(204)), 1,
          'nothing is deleted: the documents keep naming it');
select is(pg_temp.archive(1, 203, true, 1), 'ERR DKU04', 'a member''s own billing identity is answered as an unknown id');
select is((pg_temp.archive(1, 204, false, 2)::jsonb ->> 'archived'), 'false', 'it is taken back');
select is(pg_temp.archived(204), 'false', 'and offered again');

select * from finish();
rollback;
