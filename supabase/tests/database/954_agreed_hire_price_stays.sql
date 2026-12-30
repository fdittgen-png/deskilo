-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The price of a hired room that was agreed stays, whatever employment is entered later. Agreed on Monday, employment
-- entered on Tuesday with a day before: the room of Wednesday is charged once at the agreed price, by the hour and flat, and
-- a late cancelling costs its share. The list for whoever invoices, the practitioner's own page and the quote say the same.
-- Whoever is employed when they reserve or move hires nothing. What was over before the update and had cost nothing for the
-- sake of an employment stays without a charge, also in a business at rest. The business is in Tokyo and its rooms are used
-- around midnight, when it is still the day before in UTC.
-- Rolled back.
begin;
select plan(29);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00009542' || lpad(n::text, 4, '0'))::uuid;
$$;
-- what person [n] reads of [p_sql], or the refusal's code and its detail
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
create function pg_temp.today() returns date language sql stable as $f$ select (now() at time zone 'Asia/Tokyo')::date $f$;
-- wall time [p_time] of the business, [p_day] days from today
create function pg_temp.at(p_day int, p_time text) returns timestamptz language sql stable as $f$
  select (pg_temp.today() + p_day + p_time::time) at time zone 'Asia/Tokyo'
$f$;
create function pg_temp.rid(p_req int) returns uuid language sql as $f$
  select (outcome ->> 'reservation_id')::uuid from public.session_requests where request_id = pg_temp.u(p_req)
$f$;
-- the price in force for the reservation of request [p_req]
create function pg_temp.price(p_req int) returns text language sql as $f$
  select coalesce((select concat_ws(' ', units, unit, mode, amount_minor) from public.session_room_hires
                    where reservation_id = pg_temp.rid(p_req) and superseded_at is null), 'none')
$f$;
-- person [p_user] reserves room [p_room] for their own work, and the price that was agreed
create function pg_temp.reserve(p_user int, p_req int, p_room int, p_day int, p_from text, p_to text) returns text language plpgsql as $f$
declare
  v text := pg_temp.run_as(p_user, format('select public.reserve_session_room_once(%L, %L, %L, %L, %L, %L, null, null)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.u(p_room), 'own_work', pg_temp.at(p_day, p_from), pg_temp.at(p_day, p_to)));
begin
  return case when v like 'ERR%' then v else pg_temp.price(p_req) end;
end $f$;
create function pg_temp.move(p_user int, p_req int, p_of int, p_day int, p_from text, p_to text) returns text language plpgsql as $f$
declare
  v text := pg_temp.run_as(p_user, format('select public.move_session_room_reservation_v1(%L, %L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.rid(p_of), pg_temp.at(p_day, p_from), pg_temp.at(p_day, p_to)));
begin
  return case when v like 'ERR%' then v else pg_temp.price(p_of) end;
end $f$;
-- moves the reservation of [p_req] and its price to start at [p_at], as if the time had passed until then
create function pg_temp.shift(p_req int, p_at timestamptz) returns void language sql as $f$
  update public.session_room_hires set cancel_until = cancel_until + (p_at - starts_at), starts_at = p_at, ends_at = ends_at + (p_at - starts_at)
   where reservation_id = pg_temp.rid(p_req) and superseded_at is null;
  update public.session_room_reservations set starts_at = p_at, ends_at = ends_at + (p_at - starts_at),
         occupied = tstzrange(p_at, ends_at + (p_at - starts_at), '[)') where id = pg_temp.rid(p_req);
$f$;
-- everything charged for it: what for, how much, the days since the day it counts for, and whether it is invoiced
create function pg_temp.owed(p_req int) returns text language sql as $f$
  select coalesce(string_agg(concat_ws(' ', kind, amount_minor, pg_temp.today() - service_date,
                                       case when invoice_id is null then coalesce(held_reason, 'open') else 'invoiced' end), ', '), 'none')
    from public.session_room_hire_charges where reservation_id = pg_temp.rid(p_req)
$f$;
create function pg_temp.bill() returns text language sql as $f$
  select pg_temp.run_as(1, format('select public.session_room_hire_bill_due(%L)::text', pg_temp.u(101)))
$f$;
-- how the hire stands in the list of whoever only invoices it: to_come, due, invoiced, or nothing
create function pg_temp.listed(p_req int) returns text language sql as $f$
  select coalesce((select x ->> 'hire' from jsonb_array_elements(pg_temp.run_as(4, format('select public.session_room_reservations_v1(%L, %L, %L)::text',
    pg_temp.u(101), pg_temp.at(-20, '00:00'), pg_temp.at(20, '00:00')))::jsonb) x where x ->> 'reservation_id' = pg_temp.rid(p_req)::text), 'nothing')
$f$;
-- the owner enters, on the practitioner's page, that practitioner [p_who] is employed from day [p_from] on, or until [p_until]
create function pg_temp.employ(p_who int, p_from int, p_until int default null) returns text language sql as $f$
  select case when pg_temp.run_as(1, format('select public.session_practitioner_save_v1(%L, %L, %L, %L, null, null, null, %L)::text',
    pg_temp.u(101), pg_temp.u(500 + p_who), 'P' || p_who, '', jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('kind', 'employee',
      'member_id', pg_temp.u(200 + p_who), 'valid_from', pg_temp.today() + p_from, 'valid_until', pg_temp.today() + p_until)))))
    = pg_temp.u(500 + p_who)::text then 'employed' else 'not saved' end
$f$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'agreed9542-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Studio Agreed', 'FR', 'EUR', 'Asia/Tokyo', pg_temp.u(1), 'dev',
   '{"configurableSettings": true, "adminInvoicing": true, "invoicing": true, "standaloneInvoicing": true, "services": true,
     "placeBooking": true, "billingCustomers": true, "spaceRental": true,
     "sessions": true, "sessionRoomReservations": true, "sessionRoomHire": true}',
   '{"member": ["makeReservations", "reserveRooms"], "admin": ["issueInvoices"]}',
   'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120', '4 avenue de Castelnau, 34120 Pézenas');
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
-- 1 the owner; 2 Emil, 3 Dalia and 5 Noor practise and hire rooms; 4 Mia only issues invoices
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n in (1, 4), 'active', '2026-01-01' from generate_series(1, 5) n;
update public.profiles set display_name = 'Person ' || right(id::text, 1), street = '1 rue X', postal_code = '75001', city = 'Paris', country_code = 'FR'
 where id in (pg_temp.u(2), pg_temp.u(3), pg_temp.u(5));
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from) values
  (pg_temp.u(311), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01') on conflict do nothing;
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery, supply_class, vat_rate_id) values
  (pg_temp.u(301), pg_temp.u(101), 'Room hire', 0, 60, 'class', 1, 'on_site', 'general', pg_temp.u(311));
-- 401 costs 18.00 an hour, 402 costs 50.00 however long
insert into public.session_rooms (id, workspace_id, name, kind, capacity, reserve_own_work, reserve_from_minute, reserve_until_minute) values
  (pg_temp.u(401), pg_temp.u(101), 'Treatment room', 'treatment', 6, true, 0, 1440),
  (pg_temp.u(402), pg_temp.u(101), 'Loft', 'loft', 6, true, 0, 1440);
insert into public.session_practitioners (id, workspace_id, display_name, member_id)
select pg_temp.u(500 + n), pg_temp.u(101), 'P' || n, pg_temp.u(200 + n) from unnest(array[2, 3, 5]) n;

select is(pg_temp.run_as(1, format('select public.set_price_rule_lines_v1(%L, %L, %L, %L, null)::text', pg_temp.u(101), 'session_room', pg_temp.u(401), '[{"unit": "hour", "price_minor": 1800}]'))
  || pg_temp.run_as(1, format('select public.set_price_rule_lines_v1(%L, %L, %L, %L, null)::text', pg_temp.u(101), 'session_room', pg_temp.u(402), '[{"unit": "hour", "mode": "flat", "price_minor": 5000}]'))
  not like '%ERR%', true, 'the owner prices one room by the hour and the other flat');
do $do$
begin
  for n in 1..3 loop
    perform pg_temp.run_as(1, format('select public.session_practitioner_billing_customer_set_v1(%L, %L, %L)::text', pg_temp.u(101),
      pg_temp.u(500 + (array[2, 3, 5])[n]), pg_temp.u(200 + (array[2, 3, 5])[n])));
  end loop;
  perform pg_temp.run_as(1, format('select public.set_setting(%L, %L, %L, %L)::text', pg_temp.u(101), 'sessions.room_hire_service', to_jsonb(pg_temp.u(301)), ''));
  perform pg_temp.run_as(1, format('select public.set_setting(%L, %L, %L, %L)::text', pg_temp.u(101), 'sessions.room_hire_invoicing', '"reservation"', ''));
  perform pg_temp.run_as(1, format('select public.set_setting(%L, %L, %L, %L)::text', pg_temp.u(101), 'sessions.room_hire_late_share', '50', ''));
end $do$;

-- ── agreed on Monday ──────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.reserve(2, 9001, 401, 2, '00:30', '03:30'), '3 hour per_unit 5400', 'agreed on Monday: the room of Wednesday, by the hour');
select is(pg_temp.reserve(2, 9002, 402, 2, '00:30', '03:30'), '3 hour flat 5000', 'and another at a flat price');
select is(pg_temp.reserve(2, 9003, 401, 3, '09:00', '11:00'), '2 hour per_unit 3600', 'a third, which will be cancelled late');
select is(pg_temp.reserve(2, 9004, 401, 4, '09:00', '11:00'), '2 hour per_unit 3600', 'a fourth, which will be moved');

-- ── employed on Tuesday, from a day before ────────────────────────────────────────────────────────────────────────
select is(pg_temp.employ(2, -10), 'employed', 'on Tuesday the owner enters an employment that began before');
select is(pg_temp.reserve(2, 9005, 401, 5, '09:00', '11:00'), 'none', 'a room reserved while employed costs nothing');
select is(pg_temp.listed(9001) || ' ' || pg_temp.listed(9005), 'to_come nothing', 'whoever invoices sees the agreed one coming, and not the other');
do $do$
begin
  perform pg_temp.shift(9001, pg_temp.at(-1, '00:30'));
  perform pg_temp.shift(9002, pg_temp.at(-1, '00:30'));
  perform pg_temp.shift(9005, pg_temp.at(-2, '09:00'));
  perform pg_temp.shift(9003, now() + interval '2 hours');
end $do$;
select is(pg_temp.listed(9001) || ' ' || pg_temp.listed(9005), 'due nothing', 'once used it is due');
select is(pg_temp.bill(), '2', 'the run invoices the two that were agreed');
select is(pg_temp.owed(9001), 'hire 5400 1 invoiced', 'the room of Wednesday is charged once at the agreed price, for the day of the business');
select is(pg_temp.owed(9002), 'hire 5000 1 invoiced', 'the flat one at its flat price');
select is(pg_temp.owed(9005), 'none', 'the one reserved while employed is not charged');
select is(pg_temp.bill() || ' ' || pg_temp.owed(9001) || ' ' || pg_temp.listed(9001), '0 hire 5400 1 invoiced invoiced', 'a second run charges nothing again');

-- ── cancelled late ────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.run_as(2, format('select public.session_room_hire_v1(%L, %L) ->> %L', pg_temp.u(101), pg_temp.rid(9003), 'cancel_now_minor')), '1800',
  'the practitioner reads what cancelling costs now');
select is(pg_temp.run_as(2, format('select public.cancel_session_room_reservation_v1(%L, %L, %L) ->> %L', pg_temp.u(101), pg_temp.u(9103), pg_temp.rid(9003), 'late_charge'))
  || ' ' || pg_temp.owed(9003), 'true late_cancellation 1800 0 open', 'and owes that share of the agreed price');

-- ── agreed again by a move ────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.move(2, 9104, 9004, 4, '12:00', '14:00'), 'none', 'moved while employed it is agreed again, and costs nothing');
do $do$ begin perform pg_temp.shift(9004, pg_temp.at(-3, '09:00')); end $do$;
select is(pg_temp.bill() || ' ' || pg_temp.owed(9004), '1 none', 'nor is it charged when it is over; the run invoices the late cancelling');

-- ── employed until a day ──────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.employ(3, -10, 5), 'employed', 'Dalia is employed until the fifth day');
select is(pg_temp.reserve(3, 9011, 401, 4, '22:00', '23:00') || ', ' || pg_temp.reserve(3, 9012, 401, 5, '00:00', '01:00'), 'none, 1 hour per_unit 1800',
  'the last evening costs nothing; the first hour after midnight costs the price of the terms');
do $do$
begin
  perform pg_temp.shift(9011, pg_temp.at(-4, '22:00'));
  perform pg_temp.shift(9012, pg_temp.at(-4, '00:00'));
end $do$;
select is(pg_temp.bill() || ' ' || pg_temp.owed(9011) || ' ' || pg_temp.owed(9012), '1 none hire 1800 4 invoiced', 'and so they are charged');

-- ── what was over before the update ───────────────────────────────────────────────────────────────────────────────
-- 9021 and 9022 were agreed and are over without a charge, the first on a day Noor is employed; the business rests
select is(pg_temp.reserve(5, 9021, 401, 6, '09:00', '11:00') || ', ' || pg_temp.reserve(5, 9022, 401, 7, '09:00', '11:00') || ', ' || pg_temp.reserve(5, 9023, 401, 8, '09:00', '11:00'),
  '2 hour per_unit 3600, 2 hour per_unit 3600, 2 hour per_unit 3600', 'before the update Noor agreed on three rooms');
select is(pg_temp.employ(5, -6), 'employed', 'and an employment was entered later');
do $do$
begin
  perform pg_temp.shift(9021, pg_temp.at(-5, '09:00'));
  perform pg_temp.shift(9022, pg_temp.at(-8, '09:00'));
end $do$;
insert into public.businesses_at_rest (workspace_id, reason) values (pg_temp.u(101), 'other');
do $do$ begin perform set_config('deskilo.at_rest', '', true); end $do$;
-- BEGIN UPGRADE 1530_agreed_room_price_stays.sql
do $upgrade$
begin
  -- a business at rest is marked too: it goes on one day, and its past is then not charged either
  perform set_config('deskilo.at_rest', '-', true);
  update public.session_room_hires h set employment_asked = true
    from public.session_room_reservations x
   where x.workspace_id = h.workspace_id and x.id = h.reservation_id and h.superseded_at is null
     and x.state = 'reserved' and x.ends_at <= public.business_now(x.workspace_id)
     and not exists (select 1 from public.session_room_hire_charges c where c.reservation_id = x.id)
     and public.session_room_hire_employed(h.workspace_id, h.practitioner_id, h.starts_at);
  perform set_config('deskilo.at_rest', '', true);
end
$upgrade$;
-- END UPGRADE
delete from public.businesses_at_rest where workspace_id = pg_temp.u(101);
do $do$ begin perform pg_temp.shift(9023, pg_temp.at(-4, '09:00')); end $do$;
select is((select string_agg(employment_asked::text, ' ' order by starts_at) from public.session_room_hires
            where practitioner_id = pg_temp.u(505) and superseded_at is null), 'false true false', 'only the one that was over and had cost nothing is marked');
select is(pg_temp.listed(9021) || ' ' || pg_temp.listed(9022) || ' ' || pg_temp.listed(9023), 'nothing due due', 'whoever invoices is not offered it');
select is(pg_temp.bill(), '2', 'the first run after the update invoices the two others');
select is(pg_temp.owed(9021), 'none', 'the past is not charged by surprise');
select is(pg_temp.owed(9022) || ', ' || pg_temp.owed(9023), 'hire 3600 8 invoiced, hire 3600 4 invoiced', 'what waited for its charge gets it, and so does what is used after the update');
select is(pg_temp.run_as(1, format('select public.session_room_hire_invoice_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.rid(9021), pg_temp.u(9121))) like '%hire_not_due%',
  true, 'nor is it invoiced by hand');
select * from finish();
rollback;
