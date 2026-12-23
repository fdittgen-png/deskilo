-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4720 R1 (1118): a place's rental rate card on the shared price rule.
-- The case rows between the markers are the one list of cases, in a shape another reader of the rules can run as
-- well. Times are local (Europe/Paris), the
-- half-day boundary 13:00 and the half-day length 4 hours. Then a rate card: lines on a table and on a seat, priced
-- by band and by the cheapest unit, a seat taking its table's lines only when told to, a rental of a seat and of a
-- table for a length, and an office priced by its fees as before (the fees are its lines now). Rolled back.
begin;
select plan(33);

-- ── the price a signed-in owner is shown ──
-- This part stands before every other: the owner of the database may call anything, and Postgres checks the right to a
-- function once in a transaction, at its first call. A count asked for further down as that owner would let the later
-- calls of a signed-in person through, and this part would pass whatever that person may call.
create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00004720' || lpad(n::text, 4, '0'))::uuid;
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(5), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
        'signedin4720@example.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, role_permissions, feature_flags)
values (pg_temp.u(105), 'Signed in 4720', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(5), '{}',
        '{"placeBooking": true, "billingCustomers": true, "spaceRental": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(205), pg_temp.u(105), pg_temp.u(5), true, true, 'active', '2026-01-01');
insert into public.levels (id, workspace_id, name) values (pg_temp.u(501), pg_temp.u(105), 'Rez');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  (pg_temp.u(502), pg_temp.u(105), pg_temp.u(501), 'Bureau 1', 0, 0, 10, 10),
  (pg_temp.u(503), pg_temp.u(105), pg_temp.u(501), 'Parking1', 20, 0, 10, 10);
insert into public.price_rule_lines (workspace_id, office_id, unit, price_minor, currency)
select pg_temp.u(105), pg_temp.u(502), l.unit, l.price, 'EUR'
  from (values ('hour', 2400), ('half_day', 8000), ('day', 15000), ('week', 60000), ('month', 200000), ('year', 2000000),
               ('flat', 5000)) l(unit, price)
union all select pg_temp.u(105), pg_temp.u(503), 'month', 7200, 'EUR';

-- The quote of an office in a unit, asked with the rights and the claims of the signed-in owner: "units × unit = amount",
-- or the state and the words of the refusal.
create function pg_temp.signed_in_quote(office int, starts text, ends text, unit text) returns text language plpgsql as $f$
declare v jsonb;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(5), 'role', 'authenticated')::text, true);
  set local role authenticated;
  v := public.price_rule_quote('00000000-0000-4000-8000-000047200105', 'office',
         ('00000000-0000-4000-8000-000047200' || office)::uuid, starts::timestamptz, ends::timestamptz, unit);
  reset role;
  return coalesce((v ->> 'units') || ' × ' || (v ->> 'unit') || ' = ' || (v ->> 'amount_minor'), 'no price');
exception when others then
  reset role;
  return sqlstate || ' ' || sqlerrm;
end $f$;

select is(pg_temp.signed_in_quote(502, '2026-12-16 09:00+01', '2026-12-16 11:00+01', 'hour'), '2 × hour = 4800',
          'a signed-in owner gets the hour price');
select is(pg_temp.signed_in_quote(502, '2026-12-16 09:00+01', '2026-12-16 11:00+01', 'half_day'), '1 × half_day = 8000',
          'and the half-day price');
select is(pg_temp.signed_in_quote(502, '2026-12-16 09:00+01', '2026-12-17 00:00+01', 'day'), '1 × day = 15000',
          'and the day price');
select is(pg_temp.signed_in_quote(502, '2026-12-14 00:00+01', '2026-12-21 00:00+01', 'week'), '1 × week = 60000',
          'and the week price');
select is(pg_temp.signed_in_quote(503, '2026-12-22 12:31+01', '2027-01-22 12:31+01', 'month'), '1 × month = 7200',
          'and the month price of a parking place');
select is(pg_temp.signed_in_quote(502, '2026-12-22 00:00+01', '2027-12-22 00:00+01', 'year'), '1 × year = 2000000',
          'and the year price');
select is(pg_temp.signed_in_quote(502, '2026-12-16 09:00+01', '2026-12-18 11:00+01', 'flat'), '1 × flat = 5000',
          'and the price of one booking, whatever its length');
select is(pg_temp.signed_in_quote(503, '2026-12-16 09:00+01', '2026-12-16 11:00+01', 'hour'), 'no price',
          'a length no line prices is answered as no price, not as an error');

create temp table unit_cases (unit text, gran text, from_local text, to_local text, n int);
insert into unit_cases values
-- units-cases:begin
  ('hour', 'half_day', '2026-03-02 09:00', '2026-03-02 10:00', 1),
  ('hour', 'half_day', '2026-03-02 09:00', '2026-03-02 10:30', 2),
  ('hour', 'half_day', '2026-03-29 01:00', '2026-03-29 04:00', 2),
  ('half_day', 'half_day', '2026-03-02 09:00', '2026-03-02 12:00', 1),
  ('half_day', 'half_day', '2026-03-02 09:00', '2026-03-02 14:00', 2),
  ('half_day', 'half_day', '2026-03-02 14:00', '2026-03-03 00:00', 1),
  ('half_day', 'half_day', '2026-03-02 09:00', '2026-03-03 10:00', 3),
  ('half_day', 'hours', '2026-03-02 09:00', '2026-03-02 12:00', 1),
  ('half_day', 'hours', '2026-03-02 09:00', '2026-03-02 17:30', 2),
  ('half_day', 'hours', '2026-03-02 09:00', '2026-03-03 10:00', 4),
  ('day', 'half_day', '2026-03-02 09:00', '2026-03-02 18:00', 1),
  ('day', 'half_day', '2026-03-02 09:00', '2026-03-03 09:00', 2),
  ('day', 'half_day', '2026-03-02 00:00', '2026-03-03 00:00', 1),
  ('day', 'half_day', '2026-03-28 00:00', '2026-03-30 00:00', 2),
  ('week', 'half_day', '2026-03-02 00:00', '2026-03-09 00:00', 1),
  ('week', 'half_day', '2026-03-02 09:00', '2026-03-09 09:00', 2),
  ('week', 'half_day', '2026-03-02 00:00', '2026-03-16 00:00', 2),
  ('month', 'half_day', '2026-01-05 09:00', '2026-02-04 09:00', 1),
  ('month', 'half_day', '2026-01-05 09:00', '2026-02-05 09:00', 1),
  ('month', 'half_day', '2026-01-05 09:00', '2026-02-06 09:00', 2),
  ('month', 'half_day', '2026-01-31 09:00', '2026-02-28 09:00', 1),
  ('month', 'half_day', '2026-01-31 09:00', '2026-03-01 09:00', 2),
  ('month', 'half_day', '2026-03-02 09:00', '2026-03-02 10:00', 1),
  ('year', 'half_day', '2026-01-05 09:00', '2027-01-05 09:00', 1),
  ('year', 'half_day', '2026-01-05 09:00', '2027-01-06 09:00', 2),
  ('flat', 'half_day', '2026-03-02 09:00', '2026-05-02 09:00', 1),
  ('session', 'half_day', '2026-03-02 09:00', '2026-03-02 10:00', 1),
  ('day', 'half_day', '2026-03-02 09:00', '2026-03-02 09:00', 0),
-- units-cases:end
  (null, null, null, null, null);
delete from unit_cases where unit is null;

create temp table span_cases (unit text, gran text, from_local text, n int, to_local text);
insert into span_cases values
-- span-cases:begin
  ('hour', 'half_day', '2026-03-02 09:00', 3, '2026-03-02 12:00'),
  ('half_day', 'half_day', '2026-03-02 09:00', 1, '2026-03-02 13:00'),
  ('half_day', 'half_day', '2026-03-02 09:00', 2, '2026-03-03 00:00'),
  ('half_day', 'half_day', '2026-03-02 09:00', 3, '2026-03-03 13:00'),
  ('half_day', 'half_day', '2026-03-02 14:00', 1, '2026-03-03 00:00'),
  ('half_day', 'hours', '2026-03-02 09:00', 1, '2026-03-02 13:00'),
  ('half_day', 'hours', '2026-03-02 09:00', 2, '2026-03-02 17:00'),
  ('half_day', 'hours', '2026-03-02 09:00', 3, '2026-03-03 04:00'),
  ('day', 'half_day', '2026-03-02 09:00', 1, '2026-03-03 00:00'),
  ('day', 'half_day', '2026-03-28 09:00', 2, '2026-03-30 00:00'),
  ('week', 'half_day', '2026-03-02 09:00', 1, '2026-03-09 00:00'),
  ('month', 'half_day', '2026-01-31 09:00', 1, '2026-02-28 09:00'),
  ('month', 'half_day', '2026-01-31 09:00', 2, '2026-03-31 09:00'),
  ('year', 'half_day', '2026-02-28 09:00', 1, '2027-02-28 09:00'),
-- span-cases:end
  (null, null, null, null, null);
delete from span_cases where unit is null;

create function pg_temp.rules(p_gran text) returns jsonb language sql as $$
  select jsonb_build_object('granularity', p_gran, 'half_boundary_minutes', 780, 'half_day_hours', 4)
$$;
create function pg_temp.at(p_local text) returns timestamptz language sql as $$
  select p_local::timestamp at time zone 'Europe/Paris'
$$;

-- ── how many units a span holds ──
select is((select string_agg(format('%s %s %s→%s: %s', c.unit, c.gran, c.from_local, c.to_local,
                                    public.price_units_in(c.unit, pg_temp.at(c.from_local), pg_temp.at(c.to_local),
                                                          'Europe/Paris', pg_temp.rules(c.gran))), '; ')
             from unit_cases c
            where public.price_units_in(c.unit, pg_temp.at(c.from_local), pg_temp.at(c.to_local), 'Europe/Paris',
                                        pg_temp.rules(c.gran)) is distinct from c.n),
          null, 'every span holds the units of its case row');
select is(public.price_units_in('fortnight', now(), now() + interval '1 day', 'Europe/Paris', '{}'), null,
          'a unit nobody knows has no count');

-- ── where a length ends ──
select is((select string_agg(format('%s %s %s +%s: %s', c.unit, c.gran, c.from_local, c.n,
                                    public.price_unit_span_end(c.unit, pg_temp.at(c.from_local), c.n, 'Europe/Paris',
                                                               pg_temp.rules(c.gran))), '; ')
             from span_cases c
            where public.price_unit_span_end(c.unit, pg_temp.at(c.from_local), c.n, 'Europe/Paris', pg_temp.rules(c.gran))
                  is distinct from pg_temp.at(c.to_local)),
          null, 'every length ends where its case row says');
select is((select string_agg(format('%s %s +%s', u.unit, g.gran, n), '; ')
             from (values ('hour'), ('half_day'), ('day'), ('week'), ('month'), ('year')) u(unit)
             cross join (values ('half_day'), ('hours')) g(gran)
             cross join unnest(array[1, 2, 3, 4, 5, 17, 120]) n
             cross join (values ('2026-01-31 09:00'), ('2026-03-02 14:00'), ('2026-03-28 23:30')) s(from_local)
            where public.price_units_in(u.unit, pg_temp.at(s.from_local),
                                        public.price_unit_span_end(u.unit, pg_temp.at(s.from_local), n, 'Europe/Paris',
                                                                   pg_temp.rules(g.gran)),
                                        'Europe/Paris', pg_temp.rules(g.gran)) <> n),
          null, 'a length of n units holds n units, for every unit');
select is(public.price_unit_span_end('flat', now(), 1, 'Europe/Paris', '{}'), null, 'a flat price has no length');
select is((select string_agg(coalesce(x::text, 'null'), ',') from (values
             (public.price_unit_span_end('day', now(), 1001, 'Europe/Paris', '{}')),
             (public.price_unit_span_end('half_day', now(), 121, 'Europe/Paris', '{}'))) v(x)), 'null,null',
          'no length above 1000 units, or above 120 half days');
select is(public.price_units_in('day', now(), now() + interval '3661 days', 'Europe/Paris', '{}'), null,
          'a span longer than ten years has no count');

-- ── a rate card ──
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
-- level 301 > office 302 > table 303 > seats 304 (A1), 305 (A2); office 306 on the same level; level 391 elsewhere
insert into public.levels (id, workspace_id, name) values (pg_temp.u(301), pg_temp.u(101), 'Rez'),
  (pg_temp.u(391), pg_temp.u(102), 'Ailleurs');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  (pg_temp.u(302), pg_temp.u(101), pg_temp.u(301), 'Salle Lumière', 0, 0, 10, 10),
  (pg_temp.u(306), pg_temp.u(101), pg_temp.u(301), 'Cabine', 20, 0, 10, 10);
insert into public.desks (id, workspace_id, office_id, x, y, w, h) values
  (pg_temp.u(303), pg_temp.u(101), pg_temp.u(302), 1, 1, 4, 2);
insert into public.seats (id, workspace_id, desk_id, x, y, name) values
  (pg_temp.u(304), pg_temp.u(101), pg_temp.u(303), 1, 1, 'A1'),
  (pg_temp.u(305), pg_temp.u(101), pg_temp.u(303), 2, 1, 'A2');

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
create function pg_temp.quote(kind text, place int, starts text, ends text, unit text) returns jsonb language sql as $$
  select pg_temp.q(1, format('select public.price_rule_quote(%L, %L, %L, %L, %L, %L)::text',
    pg_temp.u(101), kind, pg_temp.u(place), starts, ends, unit))::jsonb;
$$;
create function pg_temp.rent(req int, kind text, place int, starts text, unit text, n int) returns jsonb language sql as $$
  select pg_temp.q(1, format('select public.space_rental_book_v2(%L, %L, %L, %L, %L, %L, %L, %L, null)::text',
    pg_temp.u(101), pg_temp.u(req), pg_temp.u(204), kind, pg_temp.u(place), starts, unit, n))::jsonb;
$$;

select is(pg_temp.lines(2, 'desk', 303, '[{"unit":"day","price_minor":12000}]'), 'ERR DKN01',
          'a finance reader does not price a place');
select is(pg_temp.lines(1, 'desk', 303, '[{"unit":"day","from_units":1,"to_units":4,"price_minor":12000},
                                          {"unit":"day","from_units":5,"to_units":19,"price_minor":10000},
                                          {"unit":"week","price_minor":45000}]'), '',
          'the owner prices a table by the day in two bands and by the week');
select is(pg_temp.lines(1, 'seat', 304, '[{"unit":"hour","price_minor":800}]'), '', 'and a seat by the hour');
select is((select string_agg(l.unit || ':' || l.from_units || '-' || coalesce(l.to_units::text, '') || ':' || l.currency, ',' order by l.unit, l.from_units)
             from public.price_rule_lines l where l.desk_id = pg_temp.u(303) or l.seat_id = pg_temp.u(304)),
          'day:1-4:EUR,day:5-19:EUR,hour:1-:EUR,week:1-:EUR', 'the lines are kept on their table and their seat');
select is(pg_temp.lines(1, 'level', 391, '[{"unit":"day","price_minor":1000}]'), 'ERR DKK41',
          'a place of another business is refused');
select throws_ok($$insert into public.price_rule_lines (workspace_id, desk_id, seat_id, unit, price_minor, currency)
                   values ('00000000-0000-4000-8000-000047200101', '00000000-0000-4000-8000-000047200303',
                           '00000000-0000-4000-8000-000047200304', 'day', 100, 'EUR')$$, '23514', null,
                 'a line has exactly one owner');
select is(pg_temp.lines(1, 'office', 302, '[{"unit":"day","from_units":1,"to_units":4,"price_minor":12000},
                                            {"unit":"day","from_units":3,"to_units":6,"price_minor":11000}]'),
          'ERR DKK42', 'the bands of one place and unit do not overlap');

-- three days at the day price; six days are cheaper as a week, unless the length is chosen in days
select is(pg_temp.quote('desk', 303, '2026-12-14 00:00+01', '2026-12-17 00:00+01', 'day') ->> 'amount_minor', '36000',
          'three days: the first band, 3 × 120 €');
select is((select q ->> 'unit' || ' ' || (q ->> 'amount_minor')
             from pg_temp.quote('desk', 303, '2026-12-14 00:00+01', '2026-12-20 00:00+01', null) q),
          'week 45000', 'six days with no unit chosen: the week is the cheapest');
select is(pg_temp.quote('desk', 303, '2026-12-14 00:00+01', '2026-12-20 00:00+01', 'day') ->> 'amount_minor', '60000',
          'six days chosen in days: the second band, 6 × 100 €');

-- a seat without lines has no price, and takes its table's only when told to
select is(pg_temp.quote('seat', 305, '2026-12-14 00:00+01', '2026-12-15 00:00+01', null), 'null'::jsonb,
          'a seat without lines has no price');
select is(pg_temp.q(1, format('select public.set_price_rule_fallback_v1(%L, ''seat'', %L, true)::text',
                              pg_temp.u(101), pg_temp.u(305))), '', 'the owner lets the seat take its table''s prices');
select is((select q ->> 'owner_kind' || ' ' || (q ->> 'amount_minor')
             from pg_temp.quote('seat', 305, '2026-12-14 00:00+01', '2026-12-15 00:00+01', null) q),
          'desk 12000', 'the seat is priced by its table''s line, and the quote says so');

-- a rental of a seat for three hours, and of the table for two days
select is((select r ->> 'amount_cents' || ' ' || (r ->> 'unit') || ' ' || (r ->> 'units')
             from pg_temp.rent(401, 'seat', 304, '2026-12-21 09:00+01', 'hour', 3) r),
          '2400 hour 3', 'a seat rented for three hours: 3 × 8 €');
select is((select r.rental_unit || ' ' || to_char(r.ends_at at time zone 'Europe/Paris', 'HH24:MI') || ' ' ||
                  (c.price_line_id = (select l.id from public.price_rule_lines l where l.seat_id = pg_temp.u(304)))::text
             from public.reservations r join public.reservation_charges c on c.reservation_id = r.id
            where r.seat_id = pg_temp.u(304) and r.rented),
          'hour 12:00 true', 'the length set the end, and the charge names the seat''s line');
select is((pg_temp.rent(402, 'desk', 303, '2026-12-22 09:00+01', 'day', 2) ->> 'amount_cents'), '24000',
          'the table rented for two days: 2 × 120 €');

-- an office priced by its fees, as before: the fees are its lines
select is(pg_temp.q(1, format('select public.set_space_rental_fees_v1(%L, %L, null, %L::jsonb)::text', pg_temp.u(101),
                              pg_temp.u(306), '[{"unit":"hour","fee_cents":3000},{"unit":"day","fee_cents":15000}]')), '',
          'the owner prices an office by its fees');
select is((pg_temp.q(1, format('select public.space_rental_book_v1(%L, %L, %L, %L, null, %L, %L)::text', pg_temp.u(101),
                               pg_temp.u(403), pg_temp.u(204), pg_temp.u(306), '2026-12-23 08:00+01',
                               '2026-12-23 18:00+01'))::jsonb ->> 'amount_cents'), '15000',
          'its rental is charged the cheapest total of its fees');

select * from finish();
rollback;
