-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4690 step 5 (1110, space rental): an office of the business is rented to a billing customer as a booking of the office,
-- priced by the office's rental fees (the cheapest total for its time), charged to the customer's ledger and reversed
-- when the rental is cancelled. A finance reader neither prices nor rents; an archived customer, a place with no fee
-- and the feature off are refused; a second rental of the same time is refused by the place; a repeated request is
-- answered once; the customer rents a second place at the same time (one place at a time is a member's own rule, not
-- a customer's). Rolled back.
begin;
select plan(15);

create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00004690' || lpad(n::text, 4, '0'))::uuid;
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'rental4690-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 2) n;
-- 1 the owner, 2 an admin who reads the finances only
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, role_permissions, feature_flags)
values (pg_temp.u(101), 'Rental 4690', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"admin": ["viewFinances"], "member": []}',
        '{"placeBooking": true, "billingCustomers": true, "spaceRental": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active', '2026-01-01');
-- two billing customers, the second archived
insert into public.members (id, workspace_id, user_id, status, origin, subscription_pct, overage_policy) values
  (pg_temp.u(204), pg_temp.u(101), null, 'customer', 'delegated', 0, 'blocked'),
  (pg_temp.u(205), pg_temp.u(101), null, 'customer', 'delegated', 0, 'blocked');
insert into public.billing_parties (member_id, workspace_id, company, archived_at) values
  (pg_temp.u(204), pg_temp.u(101), 'Atelier Voisin SARL', null),
  (pg_temp.u(205), pg_temp.u(101), 'Old Tenant SAS', now());
insert into public.levels (id, workspace_id, name) values (pg_temp.u(301), pg_temp.u(101), 'Rez');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  (pg_temp.u(302), pg_temp.u(101), pg_temp.u(301), 'Salle Lumière', 0, 0, 10, 10),
  (pg_temp.u(303), pg_temp.u(101), pg_temp.u(301), 'Cabine', 20, 0, 10, 10);

-- as person n: the text of a scalar, or the refusal's state
create function pg_temp.q(n int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  execute p_sql into v;
  execute 'reset role';
  return coalesce(v, 'null');
exception when sqlstate 'DKK38' or sqlstate 'DKK39' or sqlstate 'DKN01' or sqlstate '42501' or sqlstate '23P01' or sqlstate 'P0001' then
  execute 'reset role';
  return 'ERR ' || sqlstate;
end $f$;
create function pg_temp.fees(n int, office int, fees text) returns text language sql as $$
  select pg_temp.q(n, format('select public.set_space_rental_fees_v1(%L, %L, null, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(office), fees));
$$;
create function pg_temp.rent(n int, req int, customer int, office int, starts text, ends text) returns text language sql as $$
  select pg_temp.q(n, format('select public.space_rental_book_v1(%L, %L, %L, %L, null, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(req), pg_temp.u(customer), pg_temp.u(office), starts, ends));
$$;

select is(pg_temp.fees(2, 302, '[{"unit":"hour","fee_cents":3000}]'), 'ERR DKN01', 'a finance reader does not price a rental');
select is(pg_temp.fees(1, 302, '[{"unit":"hour","fee_cents":3000},{"unit":"day","fee_cents":15000}]'), '',
          'the owner prices the office by the hour and by the day');
select is((select count(*)::int from public.space_rental_fees where office_id = pg_temp.u(302)), 2, 'two prices are kept');

select is(pg_temp.rent(2, 401, 204, 302, '2026-12-12 08:00+01', '2026-12-12 18:00+01'), 'ERR DKN01',
          'a finance reader does not rent a place out');
select is(pg_temp.rent(1, 402, 205, 302, '2026-12-12 08:00+01', '2026-12-12 18:00+01'), 'ERR DKK39',
          'an archived customer is refused');
select is(pg_temp.rent(1, 403, 204, 303, '2026-12-12 08:00+01', '2026-12-12 18:00+01'), 'ERR DKK38',
          'a place with no rental price is refused');

-- ten hours: the day (150 €) is cheaper than ten hours (300 €)
select is((pg_temp.rent(1, 404, 204, 302, '2026-12-12 08:00+01', '2026-12-12 18:00+01')::jsonb ->> 'amount_cents'), '15000',
          'the rental is charged the cheapest total of the place''s prices');
select is((select count(*)::int from public.reservations r
            where r.office_id = pg_temp.u(302) and r.member_id = pg_temp.u(204) and r.rented and r.status = 'reserved'), 1,
          'the rental is a booking of the office for the customer');
select is((select l.amount_cents from public.ledger_entries l join public.reservation_charges c on c.ledger_charge_id = l.id
            join public.reservations r on r.id = c.reservation_id
           where r.office_id = pg_temp.u(302) and l.member_id = pg_temp.u(204)), 15000,
          'the customer''s ledger carries the charge');
select is((pg_temp.rent(1, 404, 204, 302, '2026-12-12 08:00+01', '2026-12-12 18:00+01')::jsonb ->> 'amount_cents'), '15000',
          'a repeated request is answered once');
select is((select count(*)::int from public.reservations r where r.office_id = pg_temp.u(302) and r.rented), 1,
          'and books nothing twice');
select is(pg_temp.rent(1, 405, 204, 302, '2026-12-12 10:00+01', '2026-12-12 12:00+01'), 'ERR 23P01',
          'the same time again is refused by the place');

-- the same customer rents the cabin too, at the same time: a rental is not the member's one place at a time
select is(pg_temp.fees(1, 303, '[{"unit":"hour","fee_cents":2000}]'), '', 'the owner prices the cabin');
select is((pg_temp.rent(1, 406, 204, 303, '2026-12-12 10:00+01', '2026-12-12 12:00+01')::jsonb ->> 'amount_cents'), '4000',
          'the customer rents a second place at the same time');

update public.reservations set status = 'cancelled' where office_id = pg_temp.u(302) and rented;
select is((select count(*)::int from public.reservation_charges c join public.reservations r on r.id = c.reservation_id
            where r.office_id = pg_temp.u(302) and c.reversed_at is not null), 1,
          'a cancelled rental''s charge is reversed');

select * from finish();
rollback;
