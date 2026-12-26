-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A place is rented to whomever the business has on record (1408): a member with an account, a paused one, a client made at
-- the desk and a billing customer, each with the one record they have. An archived customer, a kiosk and a record of another
-- business are refused. The rent is on an invoice of its own, with the member's name and address, or on their month's invoice,
-- never on both. A rental uses up none of the member's plan or open bookings.
begin;
select plan(72);

create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00005570' || lpad(n::text, 4, '0'))::uuid;
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'rentmember-' || n || '@example.test', '', now(), now(), now() from generate_series(1, 6) n;
-- 1 the owner, 2 a member without the right, 3 the member who rents, 4 the owner of the other business, 5 a paused member,
-- 6 the login of the kiosk
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, role_permissions, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
select pg_temp.u(w.id), w.name, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(w.owner), '{"member": ["makeReservations"]}',
       '{"invoicing": true, "standaloneInvoicing": true, "placeBooking": true, "billingCustomers": true, "spaceRental": true}',
       'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
       '4 avenue de Castelnau, 34120 Pézenas'
  from (values (101, 'Rented to members', 1), (102, 'Other', 4)) w(id, name, owner);
update public.workspaces set vat_regime_confirmed_at = now(),
       booking_rules = coalesce(booking_rules, '{}') || '{"advance_horizon_days": 3650, "open_weekdays": [1, 2, 3, 4, 5, 6, 7], "work_start_minutes": 0, "work_end_minutes": 1440}' where id in (pg_temp.u(101), pg_temp.u(102));
delete from public.validation_policies where workspace_id in (pg_temp.u(101), pg_temp.u(102));
insert into public.vat_rates (workspace_id, label, percent, category, is_default, active, valid_from)
select pg_temp.u(w), 'Normal 20 %', 20, 'S', true, true, '2000-01-01' from unnest(array[101, 102]) w
on conflict do nothing;
update public.profiles set display_name = 'Ana Martin', first_name = 'Ana', last_name = 'Martin', street = '1 rue X',
       postal_code = '75001', city = 'Paris', country_code = 'FR' where id = pg_temp.u(3);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, is_kiosk, status, joined_at, customer_capacity) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, false, 'active', '2026-01-01', null),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, false, 'active', '2026-01-01', null),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, false, 'active', '2026-01-01', 'consumer'),
  (pg_temp.u(205), pg_temp.u(101), pg_temp.u(5), false, false, false, 'paused', '2026-01-01', 'consumer'),
  (pg_temp.u(207), pg_temp.u(101), pg_temp.u(6), false, false, true, 'active', '2026-01-01', null),
  (pg_temp.u(214), pg_temp.u(102), pg_temp.u(4), true, true, false, 'active', '2026-01-01', null);
-- 206 a client made at the desk, whose address the business keeps
insert into public.members (id, workspace_id, user_id, status, origin, managed_name, joined_at, subscription_pct, customer_capacity) values
  (pg_temp.u(206), pg_temp.u(101), null, 'active', 'delegated', 'Lea Blanc', '2026-01-01', 0, 'consumer');
insert into public.managed_identities (workspace_id, member_id, identity) values (pg_temp.u(101), pg_temp.u(206),
  '{"first_name": "Lea", "last_name": "Blanc", "street": "3 rue Z", "postal_code": "34120", "city": "Pézenas", "country_code": "FR"}');
-- 211 a billing customer, 212 an archived one
insert into public.members (id, workspace_id, user_id, status, origin, subscription_pct, overage_policy, customer_capacity) values
  (pg_temp.u(211), pg_temp.u(101), null, 'customer', 'delegated', 0, 'blocked', 'consumer'),
  (pg_temp.u(212), pg_temp.u(101), null, 'customer', 'delegated', 0, 'blocked', 'consumer');
insert into public.billing_parties (member_id, workspace_id, company, street, city, postal_code, country_code, archived_at) values
  (pg_temp.u(211), pg_temp.u(101), 'Atelier Plume', '2 rue Y', 'Pézenas', '34120', 'FR', null),
  (pg_temp.u(212), pg_temp.u(101), 'Atelier Parti', '2 rue Y', 'Pézenas', '34120', 'FR', now());
insert into public.sites (workspace_id, name, is_default) values (pg_temp.u(101), 'Main', true);
insert into public.levels (id, workspace_id, name, bookable_as_whole) values (pg_temp.u(301), pg_temp.u(101), 'Rez', true);
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  (pg_temp.u(311), pg_temp.u(101), pg_temp.u(301), 'Hall', 0, 0, 10, 10);
insert into public.desks (id, workspace_id, office_id, name, x, y, w, h) values
  (pg_temp.u(321), pg_temp.u(101), pg_temp.u(311), 'Table', 0, 0, 5, 5);
insert into public.seats (id, workspace_id, desk_id, name, x, y) values (pg_temp.u(331), pg_temp.u(101), pg_temp.u(321), 'A1', 1, 1);

-- as person n: the text of a scalar, or ERR with the code and the detail
create function pg_temp.q(n int, p_sql text) returns text language plpgsql as $f$
declare v text; v_detail text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  execute p_sql into v;
  execute 'reset role';
  return coalesce(v, 'null');
exception when others then
  get stacked diagnostics v_detail = pg_exception_detail;
  execute 'reset role';
  return 'ERR ' || sqlstate || ' ' || coalesce(nullif(v_detail, ''), sqlerrm);
end $f$;
-- the amount of an answer, or the refusal
create function pg_temp.amount(v text) returns text language sql as $$
  select case when v like 'ERR%' then v else v::jsonb ->> 'amount_cents' end;
$$;
-- the hall for two hours of a day, rented to a record
create function pg_temp.hall(p_req int, p_customer int, p_day text, n int default 1) returns text language sql as $$
  select pg_temp.amount(pg_temp.q(n, format('select public.space_rental_book_v2(%L, %L, %L, %L, %L, %L, %L, 2, null)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.u(p_customer), 'office', pg_temp.u(311), p_day || ' 10:00+02', 'hour')));
$$;
-- the same through the call of an app of the last release
create function pg_temp.hall_v1(p_req int, p_customer int, p_day text) returns text language sql as $$
  select pg_temp.amount(pg_temp.q(1, format('select public.space_rental_book_v1(%L, %L, %L, %L, null, %L, %L)::text', pg_temp.u(101),
    pg_temp.u(p_req), pg_temp.u(p_customer), pg_temp.u(311), p_day || ' 10:00+02', p_day || ' 12:00+02')));
$$;
create function pg_temp.series(p_req int, p_customer int, p_day text, p_until text) returns text language sql as $$
  select pg_temp.q(1, format('select public.space_rental_book_series_v1(%L, %L, %L, %L, %L, %L, %L, 2, null, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.u(p_customer), 'office', pg_temp.u(311), p_day || ' 10:00+02', 'hour', 'weekly', p_until));
$$;
create function pg_temp.site(p_req int, p_customer int, p_day text) returns text language sql as $$
  select pg_temp.amount(pg_temp.q(1, format('select public.site_rental_book_v1(%L, %L, %L, %L, %L, %L, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.u(p_customer), (select id from public.sites where workspace_id = pg_temp.u(101)),
    p_day || ' 09:00+02', p_day || ' 18:00+02', jsonb_build_object(pg_temp.u(301)::text, 12000))));
$$;
create function pg_temp.charge(p_customer int, p_day text) returns uuid language sql stable as $$
  select c.id from public.reservation_charges c join public.reservations r on r.id = c.reservation_id
   where r.member_id = pg_temp.u(p_customer) and (r.starts_at at time zone 'Europe/Paris')::date = p_day::date and c.reversed_at is null;
$$;
create function pg_temp.save(p_customer int, p_day text) returns text language sql as $$
  select pg_temp.q(1, format('select public.save_standalone_invoice_draft_v1(%L, null, null, %L, %L, %L, %L, %L, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(p_customer), public.workspace_today(pg_temp.u(101)), public.workspace_today(pg_temp.u(101)) + 30, '', '',
    jsonb_build_array(jsonb_build_object('reservation_charge_id', pg_temp.charge(p_customer, p_day)))));
$$;
create function pg_temp.issue(p_req int, p_saved text) returns text language sql as $$
  select case when p_saved like 'ERR%' then p_saved else pg_temp.q(1, format('select public.issue_standalone_invoice_v1(%L, %L, 1, %L)::text',
    pg_temp.u(101), p_saved::jsonb ->> 'draft_id', pg_temp.u(p_req))) end;
$$;
-- the half days of the plan a member used in June 2032
create function pg_temp.used(p_member int) returns int language sql as $$
  select used_units from public.member_month_units(pg_temp.u(p_member), '2032-06');
$$;
-- a seat the member books for themselves, a morning of June 2032
create function pg_temp.own(p_day text) returns text language sql as $$
  select left(pg_temp.q(3, format('select (public.create_reservation(%L, %L, null, %L, %L)) is not null', pg_temp.u(101), pg_temp.u(331),
    p_day || ' 08:00+02', p_day || ' 12:00+02')), 9);
$$;
-- other times for the member's booking of a day, asked by the member
create function pg_temp.retimed(p_day text, p_from text, p_until text) returns text language sql as $$
  select left(pg_temp.q(3, format('select public.update_reservation(%L, %L, %L)::text',
    (select r.id from public.reservations r where r.member_id = pg_temp.u(203) and (r.starts_at at time zone 'Europe/Paris')::date = p_day::date),
    p_day || p_from, p_day || p_until)), 9);
$$;
create function pg_temp.open(p_member int) returns jsonb language sql as $$
  select pg_temp.q(1, format('select public.rental_charges_open_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(p_member)))::jsonb -> 'charges';
$$;
create function pg_temp.buyer(p_member int) returns text language sql as $$
  select concat_ws(' | ', i.member_name, i.member_address) from public.invoices i where i.member_id = pg_temp.u(p_member) limit 1;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
select pg_temp.q(1, format('select public.set_price_rule_lines_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), k.kind, pg_temp.u(k.place), k.lines))
  from (values ('office', 311, '[{"unit":"hour","price_minor":2400}]'), ('level', 301, '[{"unit":"day","price_minor":12000}]')) k(kind, place, lines);

-- ── whom the hall is rented to ──────────────────────────────────────────────────────────────────────────────────────
create temp table before as select count(*)::int as records from public.members where workspace_id = pg_temp.u(101);
select is(pg_temp.hall(501, 203, '2032-06-01'), '4800', 'a member is rented the hall');
select is((select count(*)::int from public.members where workspace_id = pg_temp.u(101)), (select records from before),
  'and there is still one record of them');
select is((select count(*)::int from public.billing_parties where member_id = pg_temp.u(203)), 0, 'without a billing record beside it');
select is(pg_temp.hall(502, 205, '2032-06-02'), '4800', 'a paused member is rented the hall');
select is(pg_temp.hall(503, 206, '2032-06-03'), '4800', 'and so is a client made at the desk');
select is(pg_temp.hall(504, 211, '2032-06-04'), '4800', 'and a billing customer, as before');
select is(pg_temp.hall(505, 212, '2032-06-05'), 'ERR DKK39 space_rental_customer_unknown', 'an archived customer is refused');
select is(pg_temp.hall(506, 207, '2032-06-05'), 'ERR DKK39 space_rental_customer_unknown', 'a kiosk is refused');
select is(pg_temp.hall(507, 214, '2032-06-05'), 'ERR DKK39 space_rental_customer_unknown', 'a person of another business is refused');
select is(left(pg_temp.hall(508, 203, '2032-06-05', 2), 9), 'ERR DKN01', 'a member without the right rents nothing out');
select is(pg_temp.hall(509, 203, '2032-06-05'), '4800', 'the day the four asked for is rented to the member');

-- the call of the last release, a series and the whole site ask the same
select is(pg_temp.hall_v1(511, 203, '2032-06-07'), '4800', 'an app of the last release rents to a member too');
select is(pg_temp.hall_v1(512, 212, '2032-06-08'), 'ERR DKK39 space_rental_customer_unknown', 'and to no archived customer');
select is(jsonb_array_length(pg_temp.series(513, 203, '2032-07-06', '2032-07-13')::jsonb -> 'reservations'), 2,
  'the hall every week, rented to a member');
select is(left(pg_temp.series(514, 212, '2032-07-07', '2032-07-14'), 9), 'ERR DKK39', 'no series for an archived customer');
select is(pg_temp.site(515, 203, '2032-08-02'), '12000', 'a whole site is rented to a member');
select is(pg_temp.site(516, 212, '2032-08-03'), 'ERR DKK39 space_rental_customer_unknown', 'and not to an archived customer');

-- ── a rental is no use of the plan ──────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.used(203), 0, 'three rentals of June use no half day of the member''s plan');
update public.members set max_active_reservations = 1 where id = pg_temp.u(203);
select is(pg_temp.own('2032-06-09'), 'true', 'nor are they an open booking: the member books the one seat they may');
select is(pg_temp.used(203), 1, 'and that morning is the one half day used');
select is(pg_temp.own('2032-06-10'), 'ERR DKK03', 'the second one is over the limit');
select is(pg_temp.hall(517, 203, '2032-06-11'), '4800', 'and the business still rents the hall to them');
update public.reservations set status = 'checked_in', checked_in_at = starts_at
 where member_id = pg_temp.u(203) and starts_at in ('2032-06-05 10:00+02', '2032-06-09 08:00+02');
select is((select array_agg(r.rented) from public.usage_records u join public.reservations r on r.id = u.reservation_id
            where r.member_id = pg_temp.u(203)), array[false], 'both used, the seat alone is a record of use');

-- the times a rent was agreed for are not the renter's to change
select is(pg_temp.retimed('2032-06-01', ' 10:00+02', ' 11:00+02'), 'ERR DKK46', 'the member does not shorten a rental');
select isnt(pg_temp.retimed('2032-06-09', ' 08:00+02', ' 11:00+02'), 'ERR DKK46', 'their own booking is not refused so');

-- ── the invoice ─────────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.open(203) #>> '{0,customer}', 'Ana Martin', 'the rent to be invoiced names the member');
select is(pg_temp.open(206) #>> '{0,customer}', 'Lea Blanc', 'and the client made at the desk');
select is(pg_temp.open(211) #>> '{0,customer}', 'Atelier Plume', 'and the company of a billing customer');
create temp table t as select pg_temp.issue(601, pg_temp.save(203, '2032-06-01')) as ana, pg_temp.issue(602, pg_temp.save(206, '2032-06-03')) as lea;
select is((select concat(left(ana, 60), left(lea, 60)) like '%ERR%' from t), false, 'both rents are invoiced');
select is((select i.total_cents from public.invoices i where i.member_id = pg_temp.u(203)), 4800, 'the invoice of the hall is 48.00');
select matches(pg_temp.buyer(203), '^Ana MARTIN .*1 rue X', 'it names the member, with the address of their account');
select matches(pg_temp.buyer(206), '^Lea BLANC .*3 rue Z', 'the other the client of the desk, with the address the business keeps');
select matches(pg_temp.save(203, '2032-06-01'), '^ERR DKI04', 'a rent that is on an invoice is on no second one');

-- the month takes what is on no invoice of its own
create temp table m as select pg_temp.q(1, format('select public.create_invoice(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(203), '2032-06')) as id;
create function pg_temp.month_has(p_day text) returns boolean language sql as $$
  select i.lines @> jsonb_build_array(jsonb_build_object('reservation_charge_id', pg_temp.charge(203, p_day)))
    from public.invoices i, m where i.id::text = m.id;
$$;
select is(pg_temp.month_has('2032-06-05'), true, 'the month''s invoice of the member takes a rent that is on none');
select is(pg_temp.month_has('2032-06-01'), false, 'and leaves out the one that has its own');
select matches(pg_temp.save(203, '2032-06-05'), '^ERR DKI04', 'which is then not invoiced once more');
select is(jsonb_array_length(pg_temp.open(203)), 3, 'nothing of June is left to invoice, only the three of July and August');

-- ── what was agreed as a rental is ended by the business ────────────────────────────────────────────────────────────
-- the member may book and cancel for themselves; the desk is the owner. 401 runs now, 402 and 403 are a series, 404 is a seat
-- rented out, 405 starts in half an hour and its renter is there already
insert into public.reservations (id, workspace_id, member_id, office_id, seat_id, starts_at, ends_at, status, checked_in_at, rented, rental_unit) values
  (pg_temp.u(401), pg_temp.u(101), pg_temp.u(205), pg_temp.u(311), null, now() - interval '1 hour', now() + interval '1 hour', 'checked_in', now(), true, 'hour'),
  (pg_temp.u(405), pg_temp.u(101), pg_temp.u(203), pg_temp.u(311), null, now() + interval '90 minutes', now() + interval '210 minutes', 'checked_in', now(), true, 'hour');
update public.members set status = 'active' where id = pg_temp.u(205);
create function pg_temp.of_day(p_day text) returns uuid language sql as $$
  select r.id from public.reservations r where r.member_id = pg_temp.u(203) and (r.starts_at at time zone 'Europe/Paris')::date = p_day::date;
$$;
create function pg_temp.cancelled(n int, p_id uuid) returns text language sql as $$
  select left(pg_temp.q(n, format('select public.cancel_reservation(%L)::text', p_id)), 9);
$$;
create function pg_temp.state(p_id uuid) returns text language sql as $$ select status::text from public.reservations where id = p_id $$;
grant execute on all functions in schema pg_temp to authenticated, anon;
select is(pg_temp.cancelled(3, pg_temp.of_day('2032-06-11')), 'ERR DKK46', 'the member does not cancel a rental before its start');
select is(pg_temp.cancelled(1, pg_temp.of_day('2032-06-11')) || pg_temp.state(pg_temp.of_day('2032-06-11')), 'cancelled', 'the desk cancels the same one');
select is(pg_temp.cancelled(5, pg_temp.u(401)), 'ERR DKK46', 'nor one that is running');
select is(pg_temp.cancelled(1, pg_temp.u(401)) || pg_temp.state(pg_temp.u(401)), 'cancelled', 'and the desk that one too');
update public.members set max_active_reservations = null where id = pg_temp.u(203);
select pg_temp.own('2032-06-14'), pg_temp.own('2032-06-15'), pg_temp.own('2032-06-16');
select is(pg_temp.cancelled(3, pg_temp.of_day('2032-06-14')) || pg_temp.state(pg_temp.of_day('2032-06-14')), 'cancelled', 'the member cancels a booking of their own');
update public.reservations set series_id = pg_temp.u(451) where id in (pg_temp.of_day('2032-07-06'), pg_temp.of_day('2032-07-13'), pg_temp.of_day('2032-06-15'));
create function pg_temp.series_ended(p_from text default null) returns text language sql as $$
  select left(pg_temp.q(3, format('select public.cancel_series(%L, %L)::text', pg_temp.u(451), p_from)), 9);
$$;
select is(pg_temp.series_ended(), '1', 'through a series the member cancels their own booking alone');
select is(array[pg_temp.state(pg_temp.of_day('2032-06-15')), pg_temp.state(pg_temp.of_day('2032-07-06')), pg_temp.state(pg_temp.of_day('2032-07-13'))],
  array['cancelled', 'reserved', 'reserved'], 'and the rented days stand');
select is(pg_temp.series_ended(), 'ERR DKK46', 'with only rentals left, the refusal is the rental''s');
select is(pg_temp.series_ended('2032-12-01'), 'ERR P0001', 'and with nothing left it says so as before');
create function pg_temp.repeated(n int, p_id uuid) returns text language sql as $$
  select left(pg_temp.q(n, format('select public.convert_to_series(%L, %L, %L)::text', p_id,
    'weekly', '2032-07-30 12:00+02')), 9);
$$;
insert into public.reservations (id, workspace_id, member_id, seat_id, starts_at, ends_at, status, rented, rental_unit) values
  (pg_temp.u(404), pg_temp.u(101), pg_temp.u(203), pg_temp.u(331), '2032-06-17 08:00+02', '2032-06-17 12:00+02', 'reserved', true, 'hour');
select is(pg_temp.repeated(3, pg_temp.u(404)), 'ERR DKK46', 'a rented seat is not made a repeat by the member');
select is(pg_temp.repeated(1, pg_temp.u(404)), 'ERR DKK46', 'nor by the desk');
select isnt(pg_temp.repeated(3, pg_temp.of_day('2032-06-16')), 'ERR DKK46', 'a booking of their own is not refused so');

-- there before the rent begins and gone early: the times and the rent stay as they were agreed
select is(left(pg_temp.q(3, format('select public.check_out_reservation(%L)::text', pg_temp.u(405))), 3) || pg_temp.state(pg_temp.u(405)),
  'completed', 'the renter who came early checks out');
select is((select extract(epoch from r.ends_at - r.starts_at)::int || ' ' || c.amount_cents from public.reservations r
             join public.reservation_charges c on c.reservation_id = r.id and c.reversed_at is null where r.id = pg_temp.u(405)),
  '7200 4800', 'and the two hours are charged as rented');
insert into public.usage_records (id, workspace_id, member_id, reservation_id, period, reserved_from, reserved_to, checked_in_at, checked_out_at,
                                  counted_minutes, reserved_minutes, actual_minutes, space_label)
select pg_temp.u(461), r.workspace_id, r.member_id, r.id, '2032-06', r.starts_at, r.ends_at, r.starts_at, r.starts_at + interval '1 hour', 120, 120, 60, ''
  from public.reservations r where r.id = pg_temp.of_day('2032-06-07');
select lives_ok(format('select public.apply_usage_correction(%L, null)', pg_temp.u(461)), 'a record of use from before is corrected');
select is((select extract(epoch from r.ends_at - r.starts_at)::int from public.reservations r where r.id = pg_temp.of_day('2032-06-07')), 7200,
  'and does not shorten the rental');

-- an assistant is told the same, and is not first sent to ask the person about the invoice the rent stands on
create function pg_temp.assistant(p_id uuid) returns text language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(3), 'role', 'authenticated')::text, true);
  return public.mcp_op_cancel_reservation(jsonb_populate_record(null::public.mcp_call_context,
    jsonb_build_object('workspace_id', pg_temp.u(101), 'member_id', pg_temp.u(203))), jsonb_build_object('reservation_id', p_id))::text;
exception when others then return 'ERR ' || sqlstate;
end $f$;
select is(pg_temp.assistant(pg_temp.of_day('2032-06-01')), 'ERR DKK46', 'an assistant does not cancel a rental for the renter');
select isnt(pg_temp.assistant(pg_temp.of_day('2032-06-16')), 'ERR DKK46', 'a booking of their own is not refused so');

-- a rental that ran, and the person's request to delete it: a yes given without anybody deciding is not the business's
update public.workspaces set feature_flags = feature_flags || '{"deletionRequests": true}', role_permissions = role_permissions || '{"admin": []}'
 where id = pg_temp.u(101);
update public.members set is_admin = true where id = pg_temp.u(202);
insert into public.validation_policies (workspace_id, event_type, auto_validate_admin) values (pg_temp.u(101), 'reservation_delete', true);
insert into public.reservations (id, workspace_id, member_id, office_id, seat_id, starts_at, ends_at, status, rented, rental_unit) values
  (pg_temp.u(406), pg_temp.u(101), pg_temp.u(202), pg_temp.u(311), null, now() - interval '50 hours', now() - interval '48 hours', 'completed', true, 'hour'),
  (pg_temp.u(407), pg_temp.u(101), pg_temp.u(202), null, pg_temp.u(331), now() - interval '98 hours', now() - interval '96 hours', 'completed', false, null);
create function pg_temp.asked(p_id uuid) returns text language sql as $$
  select left(pg_temp.q(2, format('select (public.request_reservation_deletion(%L, null)) is not null', p_id)), 9);
$$;
select is(pg_temp.asked(pg_temp.u(406)), 'true', 'the renter may ask to delete a rental');
select is(pg_temp.state(pg_temp.u(406)) || (select ' ' || e.status::text from public.events e where e.type = 'reservation_delete'
            and e.payload ->> 'reservation_id' = pg_temp.u(406)::text), 'completed pending', 'and the business decides, whatever is decided by itself');
select is(pg_temp.asked(pg_temp.u(407)) || pg_temp.state(pg_temp.u(407)), 'truecancelled', 'a booking of their own is deleted at once, as set');

-- ── a rental is not where the person sits ──────────────────────────────────────────────────────────────────────────
-- the hall runs for somebody's evening while they work at their own seat: neither stands in the way of the other
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  (pg_temp.u(312), pg_temp.u(101), pg_temp.u(301), 'Studio', 20, 0, 10, 10), (pg_temp.u(313), pg_temp.u(101), pg_temp.u(301), 'Cellar', 40, 0, 10, 10),
  (pg_temp.u(314), pg_temp.u(101), pg_temp.u(301), 'Attic', 60, 0, 10, 10);
insert into public.desks (id, workspace_id, office_id, name, x, y, w, h) values
  (pg_temp.u(322), pg_temp.u(101), pg_temp.u(312), 'Bench', 0, 0, 5, 5);
insert into public.seats (id, workspace_id, desk_id, name, x, y) values
  (pg_temp.u(332), pg_temp.u(101), pg_temp.u(322), 'B1', 1, 1), (pg_temp.u(333), pg_temp.u(101), pg_temp.u(322), 'B2', 2, 1);
insert into public.reservations (id, workspace_id, member_id, office_id, seat_id, starts_at, ends_at, status, rented, rental_unit) values
  (pg_temp.u(411), pg_temp.u(101), pg_temp.u(203), pg_temp.u(311), null, now() - interval '10 minutes', now() + interval '2 hours', 'checked_in', true, 'hour'),
  (pg_temp.u(412), pg_temp.u(101), pg_temp.u(203), null, pg_temp.u(332), now() - interval '10 minutes', now() + interval '2 minutes', 'reserved', false, null),
  (pg_temp.u(413), pg_temp.u(101), pg_temp.u(203), null, pg_temp.u(332), now() + interval '2 minutes', now() + interval '1 hour', 'reserved', false, null),
  (pg_temp.u(414), pg_temp.u(101), pg_temp.u(203), pg_temp.u(313), null, now() - interval '10 minutes', now() + interval '1 hour', 'reserved', true, 'hour'),
  (pg_temp.u(415), pg_temp.u(101), pg_temp.u(202), pg_temp.u(314), null, now() - interval '10 minutes', now() + interval '1 hour', 'checked_in', true, 'hour'),
  (pg_temp.u(416), pg_temp.u(101), pg_temp.u(202), null, pg_temp.u(333), now() - interval '10 minutes', now() + interval '1 hour', 'reserved', false, null);
update public.workspaces set role_permissions = role_permissions || '{"admin": ["makeReservations"]}' where id = pg_temp.u(101);
-- open on every day of the week, and nothing left running by the lines above
update public.workspaces set booking_rules = booking_rules || '{"open_weekdays": [1, 2, 3, 4, 5, 6, 7]}' where id = pg_temp.u(101);
update public.reservations set status = 'cancelled' where status = 'checked_in' and starts_at > now();
insert into public.member_badges (workspace_id, member_id, token_hash) values
  (pg_temp.u(101), pg_temp.u(202), public.badge_token_hash('RENT-202'));
create function pg_temp.check_in(p_id int) returns text language sql as $$
  select left(pg_temp.q(3, format('select public.check_in_reservation(%L)::text', pg_temp.u(p_id))), 9) || ' ' || pg_temp.state(pg_temp.u(p_id));
$$;
select is(pg_temp.check_in(412), ' checked_in', 'the hall they rent keeps nobody from their own seat');
select is(pg_temp.check_in(413), 'ERR DKK20 reserved', 'two seats at a time stay refused');
select is(pg_temp.check_in(414), ' checked_in', 'and at their own seat they check in to a hall they rent');
select is(left(pg_temp.q(6, format('select public.kiosk_act(%L, %L, %L, %L, now(), now() + interval ''1 hour'')::text', pg_temp.u(101), 'RENT-202',
            'check_in', pg_temp.u(333))), 9) || pg_temp.state(pg_temp.u(416)), '{"action"checked_in', 'the kiosk says the same');

-- ── the list of the person's own bookings says which is rented ─────────────────────────────────────────────────────
create function pg_temp.mine(p_direction text) returns jsonb language sql as $$
  select pg_temp.q(3, format('select public.my_reservations_page_v1(%L, %L, null, %L)::text', '2032-06-16 00:00+02', '2032-06-18 00:00+02',
    p_direction))::jsonb -> 'items';
$$;
create function pg_temp.said(p_direction text) returns text language sql as $$
  select string_agg((i ->> 'id' = pg_temp.u(404)::text)::text || ' ' || coalesce(i ->> 'rented', 'nothing'), ', ' order by n)
    from jsonb_array_elements(pg_temp.mine(p_direction)) with ordinality t(i, n);
$$;
select is(pg_temp.said('asc'), 'false false, false false, true true', 'the earliest first: two bookings of their own are no rental, the rented seat is one');
select is(pg_temp.said('desc'), 'true true, false false, false false', 'and the latest first the same');
select is((select jsonb_agg(distinct jsonb_typeof(i -> 'rented')) from jsonb_array_elements(pg_temp.mine('asc') || pg_temp.mine('desc')) i),
  '["boolean"]'::jsonb, 'as a yes or a no in every row');

-- ── customers for invoices switched off ─────────────────────────────────────────────────────────────────────────────
update public.workspaces set feature_flags = feature_flags || '{"billingCustomers": false}' where id = pg_temp.u(101);
select is(pg_temp.hall(521, 203, '2032-06-21'), '4800', 'without customers for invoices the hall is rented to a member');
select is(left(pg_temp.hall(522, 211, '2032-06-22'), 9), 'ERR DKK40', 'and to no billing customer');
select is(pg_temp.hall_v1(523, 203, '2032-06-24'), '4800', 'the call of the last release says the same');
select is(pg_temp.site(524, 203, '2032-08-04'), '12000', 'a whole site is rented to a member there too');
update public.workspaces set feature_flags = feature_flags || '{"moneyTab": false}' where id = pg_temp.u(101);
select is(left(pg_temp.hall(526, 203, '2032-06-25'), 9), 'ERR DKK40', 'with the pages of money switched off nobody rents, since nobody would see the rent');
-- the rental is off with the pages of money it needs, and a whole site answers as it does while rentals are switched off
select is(left(pg_temp.site(527, 203, '2032-08-06'), 9), 'ERR DKN01', 'nor a whole site');
update public.workspaces set feature_flags = feature_flags || '{"moneyTab": true, "spaceRental": false}' where id = pg_temp.u(101);
select is(left(pg_temp.hall(525, 203, '2032-06-23'), 9), 'ERR DKK40', 'renting out switched off, nobody rents');
select * from finish();
rollback;
