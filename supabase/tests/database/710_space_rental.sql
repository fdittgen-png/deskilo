-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4690 step 5 (1110, space rental): an office of the business is rented to a billing customer as a booking of the office,
-- priced by the office's rental fees (the cheapest total for its time), charged to the customer's ledger and reversed
-- when the rental is cancelled. A finance reader neither prices nor rents; an archived customer, a place with no fee
-- and the feature off are refused; a second rental of the same time is refused by the place; a repeated request is
-- answered once; the customer rents a second place at the same time (one place at a time is a member's own rule, not
-- a customer's). A place on a rented floor is refused with one code and a reason for each cause, and is rented out once
-- the floor is the business's own, or once the lease says the room is open to customers, which shows and books it to nobody
-- else. A series rents the same place out weekly or monthly in one request: the taken dates are
-- left out and answered, any other refusal books nothing and names its date; a class or a practitioner's reservation of a
-- room on the place takes a date like a booking does. Rolled back.
begin;
select plan(94);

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

-- ── a floor the business rents itself: its rooms are rented out only while their own rental allows it ──
insert into public.levels (id, workspace_id, name, kind) values (pg_temp.u(311), pg_temp.u(101), 'Rented floor', 'external');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  (pg_temp.u(312), pg_temp.u(101), pg_temp.u(311), 'Parking1', 0, 0, 10, 10);
insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u(313), pg_temp.u(101), '1', 'Landlord SA');

-- The owner rents the room, or the whole floor when level is set, to a customer on a day of 2027 from 10 to 12:
-- 'booked', or the code, the reason, the date and the words of the refusal.
create function pg_temp.rented_floor(req int, day text, office int, level int default null, customer int default 204) returns text language plpgsql as $f$
declare v_detail text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);
  set local role authenticated;
  perform public.space_rental_book_v1(('00000000-0000-4000-8000-000046900101')::uuid,
    ('00000000-0000-4000-8000-00004690' || lpad(req::text, 4, '0'))::uuid,
    ('00000000-0000-4000-8000-00004690' || lpad(customer::text, 4, '0'))::uuid,
    ('00000000-0000-4000-8000-00004690' || lpad(office::text, 4, '0'))::uuid,
    ('00000000-0000-4000-8000-00004690' || lpad(level::text, 4, '0'))::uuid,
    (day || ' 10:00+02')::timestamptz, (day || ' 12:00+02')::timestamptz);
  reset role;
  return 'booked';
exception when others then
  get stacked diagnostics v_detail = pg_exception_detail;
  reset role;
  return concat_ws(' | ', sqlstate, case when v_detail like '{%' then v_detail::jsonb ->> 'reason' end,
                   case when v_detail like '{%' then v_detail::jsonb ->> 'date' end, sqlerrm);
end $f$;

select is(pg_temp.fees(1, 312, '[{"unit":"hour","fee_cents":1000}]'), '', 'the owner prices a room of the rented floor');
select is(pg_temp.rented_floor(411, '2027-04-12', null, 311),
          'DKK48 | whole_level | a rented room is booked room by room, not as a whole level',
          'a rented floor is not rented out as a whole');
select is(pg_temp.rented_floor(412, '2027-04-12', 312), 'DKK48 | not_leased | that room is not rented',
          'a room without a recorded lease is refused with its reason');
insert into public.room_rentals (id, workspace_id, office_id, supplier_id, available_from, available_until, currency, status)
values (pg_temp.u(314), pg_temp.u(101), pg_temp.u(312), pg_temp.u(313), '2027-04-10', '2027-08-31', 'EUR', 'draft');
select is(pg_temp.rented_floor(413, '2027-04-12', 312), 'DKK48 | not_leased | that room is not rented',
          'a draft lease is not an active one');
update public.room_rentals set status = 'active' where id = pg_temp.u(314);
select is(pg_temp.rented_floor(414, '2027-04-09', 312),
          'DKK48 | not_yet_available | 2027-04-10 | that room is available from 2027-04-10',
          'a day before the lease starts is refused with the first day');
select is(pg_temp.rented_floor(415, '2027-09-01', 312),
          'DKK48 | no_longer_available | 2027-08-31 | that room is available until 2027-08-31',
          'a day after the lease ends is refused with the last day');
select is(pg_temp.rented_floor(416, '2027-04-12', 312), 'DKK48 | not_open_to_customer | that room is not open to you',
          'a room that is not opened to the customer is refused with its reason');
select is((select count(*)::int from public.reservations where office_id = pg_temp.u(312)), 0, 'none of them booked anything');
delete from public.room_rentals where id = pg_temp.u(314);
update public.levels set kind = 'own' where id = pg_temp.u(311);
select is(pg_temp.rented_floor(417, '2027-04-12', 312), 'booked', 'and it is rented out once the floor is the business''s own');

-- ── a series: weekly or monthly until a day, all or nothing apart from the taken dates ──
insert into public.desks (id, workspace_id, office_id, name, x, y, w, h) values
  (pg_temp.u(321), pg_temp.u(101), pg_temp.u(302), 'Table', 0, 0, 5, 5);
insert into public.seats (id, workspace_id, desk_id, name, x, y) values (pg_temp.u(322), pg_temp.u(101), pg_temp.u(321), 'S1', 1, 1);
-- a second business of a stranger, for a person who has no right here
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(3), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'rental4690-3@example.test', '',
        now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
values (pg_temp.u(102), 'Elsewhere', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(3),
        '{"placeBooking": true, "billingCustomers": true, "spaceRental": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(203), pg_temp.u(102), pg_temp.u(3), true, true, 'active', '2026-01-01');

-- Person n rents office out to the customer from starts to ends, repeated until the last day: the answer, or the code, the
-- refused date, the reason and the bound of the refusal. The preview answers the same for the dates alone.
create function pg_temp.series(n int, req int, office int, starts text, ends text, pattern text, until date,
                               customer int default 204, preview boolean default false) returns jsonb language plpgsql as $f$
declare v jsonb; v_detail text; v_id text := '00000000-0000-4000-8000-00004690';
begin
  perform set_config('request.jwt.claims', json_build_object('sub', v_id || lpad(n::text, 4, '0'), 'role', 'authenticated')::text, true);
  set local role authenticated;
  if preview then
    v := public.space_rental_series_preview_v1((v_id || '0101')::uuid, 'office', (v_id || lpad(office::text, 4, '0'))::uuid,
      starts::timestamptz, null, null, ends::timestamptz, pattern, until);
  else
    v := public.space_rental_book_series_v1((v_id || '0101')::uuid, (v_id || lpad(req::text, 4, '0'))::uuid,
      (v_id || lpad(customer::text, 4, '0'))::uuid, 'office', (v_id || lpad(office::text, 4, '0'))::uuid,
      starts::timestamptz, null, null, ends::timestamptz, pattern, until);
  end if;
  reset role;
  return v;
exception when others then
  get stacked diagnostics v_detail = pg_exception_detail;
  reset role;
  v := case when v_detail like '{%' then v_detail::jsonb else '{}'::jsonb end;
  return jsonb_build_object('refused', concat_ws(' | ', sqlstate, v ->> 'series_date', v ->> 'reason', v ->> 'dates'));
end $f$;
create function pg_temp.rentals(office int) returns int language sql as $$
  select count(*)::int from public.reservations r where r.office_id = pg_temp.u(office) and r.rented and r.status = 'reserved';
$$;

-- three of the 24 Tuesdays are taken: the office itself, a seat in it, and the whole floor
insert into public.reservations (workspace_id, member_id, office_id, seat_id, level_id, starts_at, ends_at, status) values
  (pg_temp.u(101), pg_temp.u(201), pg_temp.u(302), null, null, '2027-01-19 11:00+01', '2027-01-19 13:00+01', 'reserved'),
  (pg_temp.u(101), pg_temp.u(202), null, pg_temp.u(322), null, '2027-02-16 09:00+01', '2027-02-16 11:00+01', 'reserved'),
  (pg_temp.u(101), pg_temp.u(201), null, null, pg_temp.u(301), '2027-04-06 08:00+02', '2027-04-06 18:00+02', 'reserved');
create temp table tuesdays as
  select pg_temp.series(1, null, 302, '2027-01-05 10:00+01', '2027-01-05 12:00+01', 'weekly', '2027-06-15', preview => true) as seen,
         null::jsonb as booked;
select is((select count(*)::int from jsonb_array_elements((select seen -> 'dates' from tuesdays))), 24,
          'the list before saving holds 24 Tuesdays');
select is(pg_temp.rentals(302), 0, 'and books none of them');
update tuesdays set booked = pg_temp.series(1, 501, 302, '2027-01-05 10:00+01', '2027-01-05 12:00+01', 'weekly', '2027-06-15');
select is(pg_temp.rentals(302), 21, 'a series of 24 Tuesdays with 3 taken makes 21 rentals');
select is((select booked -> 'taken' from tuesdays), '["2027-01-19", "2027-02-16", "2027-04-06"]'::jsonb,
          'the answer lists the taken dates');
select is((select jsonb_agg(d ->> 'day' order by d ->> 'day') from tuesdays, jsonb_array_elements(seen -> 'dates') d
            where (d ->> 'taken')::boolean), (select booked -> 'taken' from tuesdays),
          'which are the ones the list named before');
select is((select (booked ->> 'amount_cents')::int from tuesdays), 21 * 6000, 'the answer adds up the booked dates');
select is((select sum((d ->> 'amount_minor')::int)::int from tuesdays, jsonb_array_elements(seen -> 'dates') d), 21 * 6000,
          'and the list named the same amount');
select is((select count(*)::int from public.reservation_charges c join public.reservations r on r.id = c.reservation_id
            where r.office_id = pg_temp.u(302) and r.starts_at > '2027-01-01' and c.amount_cents = 6000 and c.reversed_at is null), 21,
          'each date has its own charge');
select is((select array_agg(distinct to_char(r.starts_at at time zone 'Europe/Paris', 'Dy HH24:MI')) from public.reservations r
            where r.office_id = pg_temp.u(302) and r.rented and r.status = 'reserved'), array['Tue 10:00'],
          'ten o''clock stays ten o''clock over the clock change');
select is((select count(*)::int from public.reservations r where r.office_id = pg_temp.u(302) and r.rented and r.series_id is not null),
          0, 'a rental carries no series of a member''s, which its own commands would act on');
select ok(not (select seen::text from tuesdays) ~ (pg_temp.u(201)::text || '|' || pg_temp.u(202)::text || '|member'),
          'the list does not say who booked a taken date');

-- the same request again, and the same id for another one
select is((pg_temp.series(1, 501, 302, '2027-01-05 10:00+01', '2027-01-05 12:00+01', 'weekly', '2027-06-15') -> 'reservations'),
          (select booked -> 'reservations' from tuesdays), 'the same request again answers the first result');
select is(pg_temp.rentals(302), 21, 'and books nothing');
select is(pg_temp.series(1, 501, 302, '2027-01-05 10:00+01', '2027-01-05 12:00+01', 'weekly', '2027-06-22') ->> 'refused', 'DKG30',
          'the same request id with another last day is refused');

-- one date cancelled leaves the others
update public.reservations set status = 'cancelled' where office_id = pg_temp.u(302) and rented and starts_at = '2027-01-12 10:00+01';
select is(pg_temp.rentals(302), 20, 'cancelling one date leaves the others');
select is((select count(*)::int from public.reservation_charges c join public.reservations r on r.id = c.reservation_id
            where r.office_id = pg_temp.u(302) and r.starts_at > '2027-01-01' and c.reversed_at is null), 20,
          'and gives back only its own charge');

-- the end of a month, the bounds, and who may
select is((select jsonb_agg(d ->> 'day') from jsonb_array_elements(pg_temp.series(1, 502, 303, '2027-08-31 10:00+02',
            '2027-08-31 11:00+02', 'monthly', '2027-11-30') -> 'reservations') d),
          '["2027-08-31", "2027-09-30", "2027-10-31", "2027-11-30"]'::jsonb,
          'the 31st of a month without one is its last day');
select is(jsonb_array_length(pg_temp.series(1, 503, 303, '2028-01-04 10:00+01', '2028-01-04 11:00+01', 'weekly', '2029-02-20')
            -> 'reservations'), 60, 'sixty dates are booked');
select is(pg_temp.series(1, 504, 303, '2028-01-05 10:00+01', '2028-01-05 11:00+01', 'weekly', '2029-02-28') ->> 'refused', 'DKK34 | 60',
          'sixty-one are refused with the bound');
select is(pg_temp.series(1, 505, 303, '2027-01-05 10:00+01', '2027-01-05 11:00+01', 'weekly', '2027-01-04') ->> 'refused',
          'DKK41 | series_until_before_start', 'a last day before the first is refused');
select is(pg_temp.series(1, 506, 303, '2027-01-04 10:00+01', '2027-01-12 10:00+01', 'weekly', '2027-02-01') ->> 'refused',
          'DKK41 | 2027-01-11 | series_dates_overlap', 'a rental longer than a week does not repeat every week');
select is(pg_temp.series(1, 507, 303, '2028-01-04 10:00+01', '2028-01-04 11:00+01', 'weekly', '2028-01-18') ->> 'refused',
          '23P01 | series_all_taken', 'a series without one free date is refused');
select is(pg_temp.series(2, 508, 303, '2027-02-02 10:00+01', '2027-02-02 11:00+01', 'weekly', '2027-02-16') ->> 'refused', 'DKN01',
          'a finance reader rents no series out');
select is(pg_temp.series(3, null, 303, '2027-02-02 10:00+01', '2027-02-02 11:00+01', 'weekly', '2027-02-16', preview => true)
            ->> 'refused', 'DKN01', 'and a person of another business does not see which dates are taken');
select is(pg_temp.series(1, 509, 303, '2027-02-02 10:00+01', '2027-02-02 11:00+01', 'weekly', '2027-02-16', customer => 205)
            ->> 'refused', 'DKK39', 'an archived customer is refused');

-- a class and a practitioner's reservation hold the room on the cabin: those dates are taken like booked ones
update public.workspaces set feature_flags = feature_flags || '{"services": true, "sessions": true}' where id = pg_temp.u(101);
select set_config('request.jwt.claims', '', true);
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(331), pg_temp.u(101), 'Yoga', 1500, 60, 'class', 12, 'on_site');
insert into public.session_practitioners (id, workspace_id, display_name) values (pg_temp.u(332), pg_temp.u(101), 'Ana');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(332), pg_temp.u(331));
insert into public.session_rooms (id, workspace_id, name, capacity, place_kind, place_id) values
  (pg_temp.u(333), pg_temp.u(101), 'Salle Cabine', 12, 'office', pg_temp.u(303));
-- the class ends before ten, the time kept free after it does not
insert into public.sessions (workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, buffer_before_minutes,
                             buffer_after_minutes, capacity, origin, state) values
  (pg_temp.u(101), pg_temp.u(331), pg_temp.u(332), pg_temp.u(333), '2027-03-09 08:45+01', '2027-03-09 09:45+01', 0, 30, 8, 'single',
   'scheduled');
-- one that still waits for its approval holds the room, a cancelled one does not
insert into public.session_room_reservations (workspace_id, room_id, practitioner_id, purpose, state, state_reason, cancelled_at,
                                              starts_at, ends_at, occupied) values
  (pg_temp.u(101), pg_temp.u(333), pg_temp.u(332), 'own_work', 'requested', null, null, '2027-03-16 10:30+01', '2027-03-16 12:00+01',
   tstzrange('2027-03-16 10:30+01', '2027-03-16 12:00+01', '[)')),
  (pg_temp.u(101), pg_temp.u(333), pg_temp.u(332), 'own_work', 'cancelled', 'cancelled', now(), '2027-03-23 10:00+01',
   '2027-03-23 12:00+01', tstzrange('2027-03-23 10:00+01', '2027-03-23 12:00+01', '[)'));
create temp table held as
  select pg_temp.series(1, null, 303, '2027-03-02 10:00+01', '2027-03-02 11:00+01', 'weekly', '2027-03-23', preview => true) as seen,
         null::jsonb as booked;
select is((select jsonb_agg(d ->> 'day' order by d ->> 'day') from held, jsonb_array_elements(seen -> 'dates') d
            where (d ->> 'taken')::boolean), '["2027-03-09", "2027-03-16"]'::jsonb,
          'the list names the date of a class and the one of a practitioner''s reservation as taken');
select is((select array_agg(distinct k order by k) from held, jsonb_array_elements(seen -> 'dates') d, jsonb_object_keys(d) k),
          array['amount_minor', 'day', 'ends_at', 'starts_at', 'taken', 'vat_percent'], 'and says neither who nor what holds them');
select is(pg_temp.series(1, 513, 303, '2027-03-09 10:00+01', '2027-03-09 11:00+01', 'weekly', '2027-03-16') ->> 'refused',
          '23P01 | series_all_taken', 'a series whose every date is held by one or the other is refused as taken on every date');
update held set booked = pg_temp.series(1, 514, 303, '2027-03-02 10:00+01', '2027-03-02 11:00+01', 'weekly', '2027-03-23');
select is((select booked -> 'taken' from held), (select jsonb_agg(d ->> 'day' order by d ->> 'day')
            from held, jsonb_array_elements(seen -> 'dates') d where (d ->> 'taken')::boolean),
          'the booking leaves out the dates the list named');
select is((select jsonb_agg(d ->> 'day') from held, jsonb_array_elements(booked -> 'reservations') d),
          '["2027-03-02", "2027-03-23"]'::jsonb, 'and books the others');
select ok(not has_function_privilege('authenticated', 'public.space_rental_place_held(uuid, text, uuid, tstzrange)', 'execute'),
          'nobody asks past the billing right whether a place is held');

insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  (pg_temp.u(304), pg_temp.u(101), pg_temp.u(301), 'Unpriced', 40, 0, 10, 10);
select is(pg_temp.series(1, 512, 304, '2027-02-02 10:00+01', '2027-02-02 11:00+01', 'weekly', '2027-02-16') ->> 'refused',
          'DKK38 | 2027-02-02 | space_rental_no_fee', 'a date without a price refuses the series and is named');
select is((select count(*)::int from public.reservations r where r.office_id = pg_temp.u(304)), 0, 'and nothing is booked');

-- a lease that ends in the middle refuses the whole series and names the date it does not cover
update public.levels set kind = 'external' where id = pg_temp.u(311);
insert into public.room_rentals (id, workspace_id, office_id, supplier_id, available_from, available_until, currency, status)
values (pg_temp.u(314), pg_temp.u(101), pg_temp.u(312), pg_temp.u(313), '2027-04-10', '2027-05-31', 'EUR', 'active');
-- open to every active member: a billing customer without an account is in no room's audience, a member billed as a business is
update public.room_rentals set audience_all = true where id = pg_temp.u(314);
insert into public.billing_parties (member_id, workspace_id, company) values (pg_temp.u(202), pg_temp.u(101), 'Member SARL');
select is(pg_temp.series(1, 510, 312, '2027-05-18 10:00+02', '2027-05-18 12:00+02', 'weekly', '2027-06-15', customer => 202) ->> 'refused',
          'DKK48 | 2027-06-01 | no_longer_available', 'a lease that ends before one of the dates refuses the series and names it');
select is((select count(*)::int from public.reservations r where r.office_id = pg_temp.u(312) and r.starts_at > '2027-05-01'), 0,
          'and the dates before it are not booked either');
select is(pg_temp.series(1, 511, 301, '2027-07-06 10:00+02', '2027-07-06 12:00+02', 'weekly', '2027-07-20') ->> 'refused', 'DKK41',
          'a place that is not one of this business is refused');

-- ── a rented room the business opened to its customers: whoever rents places out books it for a customer, nobody else more ──
-- a member with an account who is billed as a business and is in no room's audience
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(4), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'rental4690-4@example.test', '',
        now(), now(), now());
insert into public.members (id, workspace_id, user_id, status, joined_at) values
  (pg_temp.u(206), pg_temp.u(101), pg_temp.u(4), 'active', '2026-01-01');
insert into public.billing_parties (member_id, workspace_id, company) values (pg_temp.u(206), pg_temp.u(101), 'Billed Member SARL');
update public.workspaces set feature_flags = feature_flags || '{"externalRooms": true, "levelBooking": true}' where id = pg_temp.u(101);
update public.room_rentals set audience_all = false where id = pg_temp.u(314);

-- Person n saves the lease of the room with its days unchanged: whether it is open to customers and its status, or the words
-- of the refusal. An app that does not know the switch sends no word of it: open is null then.
create function pg_temp.lease(n int, open boolean default null, state text default 'active') returns text language plpgsql as $f$
declare v jsonb; v_rev int := (select revision from public.room_rentals where office_id = pg_temp.u(312));
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', '00000000-0000-4000-8000-00004690' || lpad(n::text, 4, '0'), 'role', 'authenticated')::text, true);
  set local role authenticated;
  if open is null then
    v := public.save_room_rental_v1(p_workspace_id => '00000000-0000-4000-8000-000046900101',
      p_office_id => '00000000-0000-4000-8000-000046900312', p_supplier_id => '00000000-0000-4000-8000-000046900313',
      p_available_from => '2027-04-10', p_available_until => '2027-05-31', p_cost_kind => 'fixed_per_period', p_cost_cents => 0,
      p_period => 'month', p_status => state, p_document_id => null, p_revision => v_rev, p_audience_all => false);
  else
    v := public.save_room_rental_v1(p_workspace_id => '00000000-0000-4000-8000-000046900101',
      p_office_id => '00000000-0000-4000-8000-000046900312', p_supplier_id => '00000000-0000-4000-8000-000046900313',
      p_available_from => '2027-04-10', p_available_until => '2027-05-31', p_cost_kind => 'fixed_per_period', p_cost_cents => 0,
      p_period => 'month', p_status => state, p_document_id => null, p_revision => v_rev, p_audience_all => false,
      p_open_to_customers => open);
  end if;
  reset role;
  return concat_ws(' ', v ->> 'open_to_customers', v ->> 'status');
exception when others then
  reset role;
  return sqlerrm;
end $f$;
-- What a statement run past every login answers: '' or the words of the refusal.
create function pg_temp.tried(p_sql text) returns text language plpgsql as $f$
begin
  execute p_sql;
  return '';
exception when others then
  return sqlerrm;
end $f$;

select is(pg_temp.lease(1), 'false active', 'a lease is closed to customers until the business says otherwise');
select is(pg_temp.rented_floor(601, '2027-04-14', 312), 'DKK48 | not_open_to_customer | that room is not open to you',
          'and its room is refused to a customer as before');
select is(pg_temp.lease(1, true), 'true active', 'the owner opens the room to customers');
select is(pg_temp.rented_floor(602, '2027-04-14', 312), 'booked', 'and rents it to a customer inside the lease');
select is((select c.amount_cents from public.reservation_charges c join public.reservations r on r.id = c.reservation_id
            where r.office_id = pg_temp.u(312) and r.member_id = pg_temp.u(204) and r.rented and c.reversed_at is null
              and r.starts_at = '2027-04-14 10:00+02'), 2000, 'at the room''s rental price');

-- the other rules of the lease stay as they are
select is(pg_temp.rented_floor(603, '2027-04-09', 312),
          'DKK48 | not_yet_available | 2027-04-10 | that room is available from 2027-04-10',
          'the day before the lease is still refused');
select is(pg_temp.rented_floor(604, '2027-06-01', 312),
          'DKK48 | no_longer_available | 2027-05-31 | that room is available until 2027-05-31', 'and the day after it');
select is(pg_temp.rented_floor(605, '2027-04-15', null, 311),
          'DKK48 | whole_level | a rented room is booked room by room, not as a whole level', 'and the whole floor');
select is(pg_temp.lease(1, true, 'draft'), 'true draft', 'the lease goes back to a draft, still open to customers');
select is(pg_temp.rented_floor(606, '2027-04-15', 312), 'DKK48 | not_leased | that room is not rented',
          'and a draft lease is still not an active one');
select is(pg_temp.lease(1), 'true active', 'saved by an app that does not know the switch, the lease stays open to customers');

-- nobody else sees or books more than before
select is(pg_temp.rented_floor(607, '2027-04-15', 312, customer => 206),
          'DKK48 | not_open_to_customer | that room is not open to you', 'a member who may not book the room still may not');
select is(pg_temp.q(4, format('select count(*)::text from public.offices where id = %L', pg_temp.u(312))), '0',
          'a customer with an account does not see the room');
select is(pg_temp.q(4, format('select count(*)::text from public.levels where id = %L', pg_temp.u(311))), '0', 'nor its floor');
-- the two readers no app calls itself, asked as the person of the line above
select is(array[public.place_visible_to(pg_temp.u(206), pg_temp.u(312), null), public.room_visible(pg_temp.u(312))],
          array[false, false], 'nor is it told that the room is there');
select is(pg_temp.q(4, format('select public.room_offer_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(312))), 'ERR P0001',
          'nor is it offered the room');
select matches(pg_temp.q(4, format('select public.create_reservation(%L, null, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(312),
          '2027-04-15 10:00+02', '2027-04-15 12:00+02')), '^ERR ', 'and cannot book it');
select is(pg_temp.tried(format('insert into public.reservations (workspace_id, member_id, office_id, starts_at, ends_at, status)
          values (%L, %L, %L, %L, %L, %L)', pg_temp.u(101), pg_temp.u(206), pg_temp.u(312), '2027-04-15 10:00+02',
          '2027-04-15 12:00+02', 'reserved')), 'that room is not open to you', 'not on any other way either');
select isnt(pg_temp.tried(format('insert into public.reservations (workspace_id, member_id, office_id, starts_at, ends_at, status)
          values (%L, %L, %L, %L, %L, %L)', pg_temp.u(101), pg_temp.u(204), pg_temp.u(312), '2027-04-15 10:00+02',
          '2027-04-15 12:00+02', 'reserved')), '', 'a booking for a customer that is no rental is refused');
select is(pg_temp.tried(format('update public.members set user_id = %L where id = %L', pg_temp.u(3), pg_temp.u(204))),
          'a billing customer has no login', 'and a customer''s own record never has an account');
select is(pg_temp.lease(2, false), 'you may not manage rented rooms', 'a person without the right does not change the switch');
select is((select open_to_customers from public.room_rentals where office_id = pg_temp.u(312)), true, 'and it stays as it was');

-- a series and a move follow the same rule
select is(jsonb_array_length(pg_temp.series(1, 608, 312, '2027-04-21 10:00+02', '2027-04-21 12:00+02', 'weekly', '2027-04-28')
            -> 'reservations'), 2, 'a series is rented to a customer inside the lease');
select is(pg_temp.series(1, 609, 312, '2027-05-26 10:00+02', '2027-05-26 12:00+02', 'weekly', '2027-06-02') ->> 'refused',
          'DKK48 | 2027-06-02 | no_longer_available', 'and refused with the date the lease does not cover');
create function pg_temp.moved(from_day text, to_day text) returns text language sql as $$
  select pg_temp.tried(format('update public.reservations set starts_at = %L, ends_at = %L where office_id = %L and rented
    and starts_at = %L', to_day || ' 10:00+02', to_day || ' 12:00+02', pg_temp.u(312), from_day || ' 10:00+02'));
$$;
select is(pg_temp.moved('2027-04-28', '2027-06-02'), 'that room is available until 2027-05-31', 'a rental does not move past the lease');
select is(pg_temp.moved('2027-04-28', '2027-04-29'), '', 'and moves inside it');

-- the switch off again: what is booked stays, nothing new is booked and nothing moves
select is(pg_temp.lease(1, false), 'false active', 'the owner closes the room to customers again');
select is(pg_temp.rentals(312), 4, 'the rentals already booked stay');
select is(pg_temp.rented_floor(610, '2027-04-15', 312), 'DKK48 | not_open_to_customer | that room is not open to you',
          'a new one is refused');
select is(pg_temp.series(1, 611, 312, '2027-05-05 10:00+02', '2027-05-05 12:00+02', 'weekly', '2027-05-12') ->> 'refused',
          'DKK48 | 2027-05-05 | not_open_to_customer', 'so is a new series');
select is(pg_temp.moved('2027-04-29', '2027-04-30'), 'that room is not open to you', 'and a booked one does not move');
select is(pg_temp.tried(format('update public.reservations set status = %L, checked_in_at = now() where office_id = %L and rented
          and starts_at = %L', 'checked_in', pg_temp.u(312), '2027-04-14 10:00+02')), '', 'but its customer is checked in');
select is(pg_temp.tried(format('update public.reservations set status = %L where office_id = %L and rented and starts_at = %L',
          'cancelled', pg_temp.u(312), '2027-04-29 10:00+02')), '', 'and it is cancelled like any other');
select is(pg_temp.tried(format('update public.reservations set status = %L where office_id = %L and rented and starts_at = %L',
          'reserved', pg_temp.u(312), '2027-04-29 10:00+02')), 'that room is not open to you', 'a cancelled one does not come back');

select * from finish();
rollback;
