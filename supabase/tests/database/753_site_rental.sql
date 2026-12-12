-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- #4994 — renting a whole site books every level at its previewed price in one transaction or nothing; only a
-- billing manager may rent, and a replayed request books nothing twice.
begin;
select plan(5);
create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00004720' || lpad(n::text, 4, '0'))::uuid;
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'rate4720-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 2) n;
-- 1 the owner, 2 an admin who reads the finances only; a second business with a level of its own
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, role_permissions, feature_flags)
values (pg_temp.u(101), 'Rate card 4720', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"admin": ["viewFinances"], "member": []}',
        '{"placeBooking": true, "billingCustomers": true, "spaceRental": true}'),
       (pg_temp.u(102), 'Elsewhere 4720', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active', '2026-01-01');
insert into public.members (id, workspace_id, user_id, status, origin, subscription_pct, overage_policy) values
  (pg_temp.u(204), pg_temp.u(101), null, 'customer', 'delegated', 0, 'blocked');
insert into public.billing_parties (member_id, workspace_id, company, archived_at) values
  (pg_temp.u(204), pg_temp.u(101), 'Atelier Voisin SARL', null);
-- the business's one building, which the whole-site rental books
insert into public.sites (workspace_id, name, is_default) values (pg_temp.u(101), 'Main 4720', true);
-- level 301 > office 302 > table 303 > seats 304 (A1), 305 (A2); office 306 on the same level; level 391 elsewhere
insert into public.levels (id, workspace_id, name) values (pg_temp.u(301), pg_temp.u(101), 'Rez'),
  (pg_temp.u(391), pg_temp.u(102), 'Ailleurs');
-- as person n: the text of a scalar, or the refusal's state
create function pg_temp.q(n int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  execute p_sql into v;
  execute 'reset role';
  return coalesce(v, 'null');
exception when sqlstate 'DKK38' or sqlstate 'DKK40' or sqlstate 'DKK41' or sqlstate 'DKK42' or sqlstate 'DKN01'
               or sqlstate '23514' or sqlstate '42501' or sqlstate '23P01' or sqlstate 'P0001' then
  execute 'reset role';
  return 'ERR ' || sqlstate;
end $f$;
create function pg_temp.lines(n int, kind text, place int, lines text) returns text language sql as $$
  select pg_temp.q(n, format('select public.set_price_rule_lines_v1(%L, %L, %L, %L::jsonb)::text',
    pg_temp.u(101), kind, pg_temp.u(place), lines));
$$;

insert into public.levels (id,workspace_id,name) values (pg_temp.u(307),pg_temp.u(101),'Upper');
update public.levels set bookable_as_whole=true where workspace_id=pg_temp.u(101);
select pg_temp.lines(1,'level',301,'[{"unit":"day","price_minor":12000}]');
select pg_temp.lines(1,'level',307,'[{"unit":"day","price_minor":18000}]');
create function pg_temp.site_rent(actor int, amount int) returns text language sql as $$
  select pg_temp.q(actor,format('select public.site_rental_book_v1(%L,%L,%L,%L,%L,%L,%L::jsonb)::text',
    pg_temp.u(101),pg_temp.u(505),pg_temp.u(204),
    (select id from public.sites where workspace_id=pg_temp.u(101) and is_default),
    '2030-04-04 09:00+02','2030-04-04 18:00+02',
    jsonb_build_object(pg_temp.u(301)::text,12000,pg_temp.u(307)::text,amount)));
$$;
select is(pg_temp.site_rent(2,18000),'ERR DKN01','finance reader cannot rent');
select is(pg_temp.site_rent(1,1),'ERR DKK38','price changed after preview');
select is((select count(*) from public.reservations where workspace_id=pg_temp.u(101)),0::bigint,'all levels roll back');
select is(pg_temp.site_rent(1,18000)::jsonb->>'amount_cents','30000','combined price of both floors');
select pg_temp.site_rent(1,18000);
select is((select count(*) from public.reservations where workspace_id=pg_temp.u(101)),2::bigint,'replay books neither twice');
select * from finish();
rollback;
