-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4641 (1099): a billing customer created once per request. The same request id again answers the first customer,
-- marked replayed, and makes no second one; the same id with other content is refused and makes nothing; a request
-- needs an id; two ids are two customers; spaces around a field are the same request. Who may: as the create (a
-- coworker is refused and leaves no request behind). Rolled back.
begin;
select plan(10);

create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00004641' || lpad(n::text, 4, '0'))::uuid;
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'once4641-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
values (pg_temp.u(101), 'Once 4641', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"invoicing": true, "billingCustomers": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01');

-- as person n: the text of a scalar, or the refusal's state
create function pg_temp.q(n int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  execute p_sql into v;
  execute 'reset role';
  return coalesce(v, 'null');
exception when sqlstate 'DKG11' or sqlstate 'DKG30' or sqlstate 'DKN01' or sqlstate '42501' then
  execute 'reset role';
  return 'ERR ' || sqlstate;
end $f$;
-- a create as person n with request r and the company c
create function pg_temp.create(n int, r int, c text) returns text language sql as $$
  select pg_temp.q(n, format($s$select public.billing_customer_create_once(%L, %L::jsonb, %L)::text$s$,
    pg_temp.u(101), jsonb_build_object('company', c, 'city', 'Pezenas'), pg_temp.u(r)));
$$;
create function pg_temp.customers() returns int language sql as $$
  select count(*)::int from public.members where workspace_id = pg_temp.u(101) and status = 'customer';
$$;

create temp table first as select pg_temp.create(1, 901, 'Atelier Lumi')::jsonb a;
select ok((select a ? 'id' and not a ? 'replayed' from first), 'a create answers the customer it made');
select is(pg_temp.create(1, 901, 'Atelier Lumi')::jsonb, (select a from first) || '{"replayed": true}',
          'the same request again answers the same customer, replayed');
select is(pg_temp.create(1, 901, '  Atelier Lumi '), (select (a || '{"replayed": true}')::text from first),
          'spaces around a field are the same request');
select is(pg_temp.customers(), 1, 'and one customer is made');
select is(pg_temp.create(1, 901, 'Atelier Sol'), 'ERR DKG30', 'the same request id with another party is refused');
select is(pg_temp.customers(), 1, 'and makes nothing');
select is(pg_temp.q(1, format($s$select public.billing_customer_create_once(%L, '{"company": "X"}'::jsonb, null)::text$s$,
            pg_temp.u(101))), 'ERR DKG11', 'a create needs a request id');
select is(pg_temp.create(2, 902, 'Atelier Mer'), 'ERR DKN01', 'a coworker creates no customer');
select is(pg_temp.create(2, 901, 'Atelier Lumi'), 'ERR DKN01', 'nor reads the answer of another person''s request');
select is(pg_temp.create(1, 902, 'Atelier Mer') is distinct from (select a::text from first), true,
          'the coworker''s refused request left nothing behind: another create with that id makes its customer');

select * from finish();
rollback;
