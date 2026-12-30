-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- What a day costs that is counted by the time booked on it: a whole day two half-days of a plan or a pass from the first day of the rule on, and
-- in the months before it exactly what it cost, also on an invoice made later. A month that is over its plan never
-- holds a change that uses no more. Nobody writes the first day of the rule. Rolled back.
begin;
select plan(40);

create function pg_temp.u(n int) returns uuid language sql immutable as $$ select ('00000000-0000-4000-8000-00001549' || lpad(n::text, 4, '0'))::uuid $$;
create function pg_temp.act(n int) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true) $$;
grant execute on function pg_temp.u(int) to authenticated;
-- the month [n] months from this one, and a moment of it on the clock of the business
create function pg_temp.m(n int) returns text language sql as $$
  select to_char(date_trunc('month', now() at time zone 'Europe/Paris') + make_interval(months => n), 'YYYY-MM') $$;
create function pg_temp.t(p_month int, p_day int, p_time time) returns timestamptz language sql as $$
  select ((pg_temp.m(p_month) || '-' || lpad(p_day::text, 2, '0'))::date + p_time) at time zone 'Europe/Paris' $$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'whole-day-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 6) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, booking_rules, feature_flags, accessory_supplements_since)
values (pg_temp.u(100), 'Whole days', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"open_weekdays": [1,2,3,4,5,6,7], "work_start_minutes": 480, "half_boundary_minutes": 720, "work_end_minutes": 1080, "advance_horizon_days": 120}',
        '{"moneyTab": true, "invoicing": true, "priceNegotiations": true, "accessorySupplements": true, "useCatalogue": false, "carnets": true, "placeBooking": true}',
        '2000-01-01');
update public.workspaces set vat_regime = 'vat_registered', vat_id = 'FR40303265045', legal_id = '30326504500014', street = '4 avenue de Castelnau',
  city = 'Pézenas', postal_code = '34120', address = '4 avenue de Castelnau, 34120 Pézenas', vat_regime_confirmed_at = now() where id = pg_temp.u(100);
insert into public.vat_rates (workspace_id, label, percent, is_default) values (pg_temp.u(100), 'Standard', 20, true);
update public.workspaces set role_permissions = coalesce(role_permissions, '{}'::jsonb) || '{"member": ["makeReservations"]}' where id = pg_temp.u(100);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(100), pg_temp.u(1), true, true, 'active', '2020-01-01');
-- two people pay each half-day beyond a share of 1 %, which is one half-day in every month; the others have no share, so
-- every half-day of theirs is one of a pass
insert into public.members (id, workspace_id, user_id, status, subscription_pct, overage_policy, joined_at)
select pg_temp.u(200 + n), pg_temp.u(100), pg_temp.u(n), 'active', case when n in (2, 4) then 1 else 0 end, case when n in (2, 4) then 'payg' else 'blocked' end, '2020-01-01'
  from generate_series(2, 6) n;
update public.members set customer_capacity = 'consumer' where id = pg_temp.u(202);
update public.profiles set display_name = 'Ana Martin', first_name = 'Ana', last_name = 'Martin', street = '1 rue X', postal_code = '75001', city = 'Paris',
  country_code = 'FR' where id = pg_temp.u(2);
insert into public.price_negotiations (workspace_id, member_id, fee_cents, overage_fee_cents, valid_from, status)
values (pg_temp.u(100), pg_temp.u(202), 16000, 500, '2020-01-01', 'active'), (pg_temp.u(100), pg_temp.u(204), 0, 500, '2020-01-01', 'active');
insert into public.levels (id, workspace_id, name, price_cents) values (pg_temp.u(301), pg_temp.u(100), 'L', 3000);
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h, price_cents) values (pg_temp.u(302), pg_temp.u(100), pg_temp.u(301), 'O', 0, 0, 10, 10, 2000);
insert into public.desks (id, workspace_id, office_id, name, x, y, w, h, price_cents) values (pg_temp.u(303), pg_temp.u(100), pg_temp.u(302), 'D', 1, 1, 4, 2, 1000);
insert into public.seats (id, workspace_id, desk_id, name, x, y)
select pg_temp.u(310 + n), pg_temp.u(100), pg_temp.u(303), 'S' || n, n, 1 from generate_series(1, 6) n;
insert into public.accessories (id, workspace_id, name, supplement_cents) values (pg_temp.u(320), pg_temp.u(100), 'Screen', 500);
insert into public.seat_accessories (workspace_id, seat_id, accessory_id) values (pg_temp.u(100), pg_temp.u(312), pg_temp.u(320));

-- ── the first day of the rule ───────────────────────────────────────────────────────────────────────────────────────
select is((select whole_day_counts_two_from from public.workspaces where id = pg_temp.u(100)), date '2000-01-01', 'a new business has the rule from its beginning');
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, whole_day_counts_two_from)
values (pg_temp.u(101), 'Its own day', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '2090-01-01');
select is((select whole_day_counts_two_from from public.workspaces where id = pg_temp.u(101)), date '2000-01-01', 'a day somebody brings along is not taken over');
do $$ begin perform pg_temp.act(1); end $$;
set local role authenticated;
update public.workspaces set name = 'Renamed', whole_day_counts_two_from = '2090-01-01' where id = pg_temp.u(100);
reset role;
select is((select name || ' ' || whole_day_counts_two_from from public.workspaces where id = pg_temp.u(100)), 'Renamed 2000-01-01',
  'the owner''s app changes the name through the table, never the day');
select ok(not has_function_privilege('authenticated', 'public.booking_days(timestamptz, timestamptz, text, date)', 'execute')
          and not has_function_privilege('authenticated', 'public.member_units_missing(uuid, timestamptz)', 'execute')
          and not has_function_privilege('authenticated', 'public.day_half_days(date, date, jsonb, numeric, numeric, numeric, numeric)', 'execute')
          and not has_function_privilege('anon', 'public.day_half_days(date, date, jsonb, numeric, numeric, numeric, numeric)', 'execute'),
  'the rule and what is missing are internal');

-- this business is one that existed: the rule holds from the first of this month
set local session_replication_role = replica;
update public.workspaces set whole_day_counts_two_from = (pg_temp.m(0) || '-01')::date where id = pg_temp.u(100);
-- the same month twice, last month and next month: a whole day and two halves on the seat with the screen, a whole day
-- of the office, of the desk and of the level
insert into public.reservations (workspace_id, company_id, member_id, seat_id, desk_id, office_id, level_id, starts_at, ends_at, status)
select pg_temp.u(100), pg_temp.u(100), pg_temp.u(202), b.seat, b.desk, b.office, b.level, pg_temp.t(m, b.d, b.f), pg_temp.t(m, b.d, b.e), 'completed'
  from (values (-1), (1)) months(m),
       (values (5, time '08:30', time '17:30', pg_temp.u(312), null::uuid, null::uuid, null::uuid),
               (6, '08:00', '12:00', pg_temp.u(312), null, null, null), (6, '12:00', '18:00', pg_temp.u(312), null, null, null),
               (7, '08:00', '18:00', null, null, pg_temp.u(302), null), (8, '08:00', '18:00', null, pg_temp.u(303), null, null),
               (9, '08:00', '18:00', null, null, null, pg_temp.u(301))) b(d, f, e, seat, desk, office, level);
set local session_replication_role = origin;

-- ── the statement and the lines of an invoice, before the day and after it ──────────────────────────────────────────
create function pg_temp.said(p_month int) returns text language sql as $$
  select 'fee ' || (s ->> 'fee_cents') || ', used ' || (s ->> 'used_half_days') || ', beyond ' || (s ->> 'extra_half_days') || ' for ' || (s ->> 'overage_cents')
      || ', screen ' || (s ->> 'accessory_supplement_cents') || ', desk ' || (s ->> 'desk_supplement_cents') || ', office ' || (s ->> 'office_supplement_cents')
      || ', level ' || (s ->> 'level_supplement_cents') || ', balance ' || (s ->> 'balance_cents')
    from public.member_statement(pg_temp.u(202), pg_temp.m(p_month)) s $$;
create function pg_temp.lines(p_month int) returns text language sql as $$
  select string_agg((l.v ->> 'kind') || ' ' || (l.v ->> 'quantity') || ' = ' || (l.v ->> 'amount_cents'), ', ' order by l.o)
    from jsonb_array_elements(public.invoice_lines_for(pg_temp.u(202), pg_temp.m(p_month))) with ordinality l(v, o) $$;
-- old: before
select is(pg_temp.said(-1), 'fee 16000, used 6, beyond 5 for 2500, screen 1500, desk 1000, office 2000, level 3000, balance -26000',
  'the month before the day: its statement is what it was');
select is(pg_temp.lines(-1), 'subscription 1 = 16000, overage 5 = 2500, accessories 1 = 1500, level 1 = 3000, office 1 = 2000, desk 1 = 1000', 'the month before the day: the lines of its invoice are what they were');
-- /old
select is(pg_temp.said(1), 'fee 16000, used 10, beyond 9 for 4500, screen 2000, desk 2000, office 4000, level 6000, balance -34500',
  'a month after it: a whole day is two half-days of the plan, of the screen, the desk, the office and the level');
select is((select sum((l ->> 'amount_cents')::int)::int from jsonb_array_elements(public.invoice_lines_for(pg_temp.u(202), pg_temp.m(1))) l), 34500,
  'and the lines of its invoice come to the same');
do $$ begin perform public.create_invoice(pg_temp.u(100), pg_temp.u(202), pg_temp.m(-1), null, false, 'full', false); end $$;
select is((select total_cents from public.invoices where member_id = pg_temp.u(202)), 26000, 'the invoice of the month before, made after the day, charges the old count');
select is(pg_temp.said(-1), 'fee 16000, used 6, beyond 5 for 2500, screen 1500, desk 1000, office 2000, level 3000, balance -26000',
  'the invoiced month stays as it was');
select is((select string_agg(x.period || ' ' || x.extra_half_days, ', ' order by x.period)
             from public.member_months_extra_half_days(pg_temp.u(100), array[pg_temp.u(202), pg_temp.u(202)], array[pg_temp.m(-1), pg_temp.m(1)]) x),
  pg_temp.m(-1) || ' 5, ' || pg_temp.m(1) || ' 9', 'many months read at once: each by its own rule');
select is(public.price_units_in('half_day', pg_temp.t(1, 5, '08:30'), pg_temp.t(1, 5, '17:30'), pg_temp.u(100)), 2, 'the price of a place counts a whole day as two half-days, as it always did');

-- by the hour the hours of a day are added up, on both sides of the day
update public.workspaces set booking_rules = booking_rules || '{"granularity": "hours", "half_day_hours": 10}' where id = pg_temp.u(100);
select is((public.member_month_units(pg_temp.u(202), pg_temp.m(1))).used_units, 5, 'by the hour: five days of at most ten hours are five half-days');
select is((public.member_month_units(pg_temp.u(202), pg_temp.m(-1))).used_units, 5, 'by the hour: the same in the month before');
update public.workspaces set booking_rules = booking_rules - 'granularity' - 'half_day_hours' where id = pg_temp.u(100);

-- ── a pass of ten half-days ─────────────────────────────────────────────────────────────────────────────────────────
-- a whole day, or a part of it, booked by the person [n] themselves on their own seat
create function pg_temp.book(n int, p_day int, p_from time default '08:00', p_to time default '18:00', p_ends_on int default null) returns uuid language plpgsql as $$
declare v uuid;
begin
  perform pg_temp.act(n);
  v := public.create_reservation(pg_temp.u(100), pg_temp.u(310 + n), null, pg_temp.t(1, p_day, p_from), pg_temp.t(1, coalesce(p_ends_on, p_day), p_to), false, null, null);
  perform pg_temp.act(1);
  return v;
end $$;
create function pg_temp.booked(n int, p_day int) returns uuid language sql as $$
  select id from public.reservations where member_id = pg_temp.u(200 + n) and starts_at = pg_temp.t(1, p_day, '08:00') and status = 'reserved' $$;
create function pg_temp.left_of(n int) returns int language sql as $$ select public.member_credit_balance_of(pg_temp.u(200 + n)) $$;
insert into public.member_credits (id, workspace_id, member_id, half_days, source, expires_at)
values (pg_temp.u(400), pg_temp.u(100), pg_temp.u(203), 10, 'gift', now() + interval '1 year');
insert into public.member_credits (id, workspace_id, member_id, half_days, source, expires_at)
values (pg_temp.u(401), pg_temp.u(100), pg_temp.u(206), 2, 'gift', now() + interval '1 year');
select throws_ok($$ select pg_temp.book(3, 1, '14:00', '10:00', 2) $$, 'DKK13', null, 'a booking ends on the day it begins: one over two days is not let in');
select lives_ok($$ select pg_temp.book(3, d) from generate_series(1, 5) d $$, 'five whole days on a pass of ten');
select is(pg_temp.left_of(3), 0, 'the pass is used up after five whole days');
select throws_ok($$ select pg_temp.book(3, 6, '08:00', '12:00') $$, 'DKK02', null, 'the eleventh half-day is refused');
do $$ begin perform pg_temp.act(3); perform public.update_reservation(pg_temp.booked(3, 1), pg_temp.t(1, 1, '08:00'), pg_temp.t(1, 1, '12:00')); end $$;
select is(pg_temp.left_of(3), 1, 'a whole day changed to its morning gives one back');
do $$ begin perform public.cancel_reservation(pg_temp.booked(3, 2)); end $$;
select is(pg_temp.left_of(3), 3, 'a whole day cancelled gives both back');
select lives_ok($$ select pg_temp.book(3, 6) $$, 'and another whole day is booked with them');
select is(pg_temp.left_of(3), 1, 'which takes two');

-- somebody who pays each half-day beyond the plan
select lives_ok($$ select pg_temp.book(4, d) from generate_series(1, 5) d $$, 'five whole days, paid as they are used');
select lives_ok($$ select pg_temp.book(4, 6, '08:00', '12:00') $$, 'the eleventh half-day is not refused');
select is(public.member_statement(pg_temp.u(204), pg_temp.m(1)) ->> 'overage_cents', '5000', 'it is charged: ten of the eleven half-days, at 5.00 each');

-- the same day in two pieces uses what the whole one does, on the plan; each seat is charged for its own time
select lives_ok($$ select pg_temp.book(6, 7, '08:00', '11:55') $$, 'a morning until five to twelve, on a pass');
do $$ begin perform pg_temp.act(1); end $$;
select is(pg_temp.left_of(6), 1, 'takes one of its two half-days');
select lives_ok($$ select pg_temp.book(6, 7, '11:55', '17:55') $$, 'the rest of the day from there');
select is(pg_temp.left_of(6), 0, 'takes the other: a day is counted by the time booked on it');

-- ── a month that is over only because of the rule ───────────────────────────────────────────────────────────────────
-- two half-days granted, two whole days booked before the update: two half-days then, four now
insert into public.quota_extensions (workspace_id, member_id, period, half_days) values (pg_temp.u(100), pg_temp.u(205), pg_temp.m(1), 2);
set local session_replication_role = replica;
insert into public.reservations (id, workspace_id, company_id, member_id, seat_id, starts_at, ends_at, status)
select pg_temp.u(500 + d), pg_temp.u(100), pg_temp.u(100), pg_temp.u(205), pg_temp.u(315), pg_temp.t(1, d, '08:00'), pg_temp.t(1, d, '18:00'), 'reserved' from generate_series(1, 3) d;
set local session_replication_role = origin;
do $$ begin perform pg_temp.act(5); end $$;
select is(public.member_statement(pg_temp.u(205), pg_temp.m(1)) ->> 'used_half_days', '6', 'three whole days, two half-days covered: the bookings stay and the statement says what they use');
select throws_ok($$ select pg_temp.book(5, 10, '08:00', '12:00') $$, 'DKK02', null, 'a new booking of that month is refused');
do $$ begin perform pg_temp.act(5); end $$;
select lives_ok($$ select public.move_reservation(pg_temp.u(501), pg_temp.u(601), p_seat_id => pg_temp.u(316)) $$, 'one of its bookings moves to another seat');
select lives_ok($$ select public.update_reservation(pg_temp.u(501), pg_temp.t(1, 1, '08:30'), pg_temp.t(1, 1, '17:30')) $$, 'or begins later');
select lives_ok($$ select public.update_reservation(pg_temp.u(501), pg_temp.t(1, 1, '08:30'), pg_temp.t(1, 1, '12:00')) $$, 'it is shortened to its morning');
select throws_ok($$ select public.update_reservation(pg_temp.u(501), pg_temp.t(1, 1, '08:30'), pg_temp.t(1, 1, '17:30')) $$, 'DKK02', null, 'and does not grow back');
select lives_ok($$ select public.cancel_reservation(pg_temp.u(502)) $$, 'another one is cancelled');
select is(public.member_statement(pg_temp.u(205), pg_temp.m(1)) ->> 'used_half_days', '3', 'three half-days are left of the six');

-- ── the update itself ───────────────────────────────────────────────────────────────────────────────────────────────
-- three businesses at one moment, 31 January 2029, 23:30 in Paris: in Auckland it is February already
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by)
values (pg_temp.u(110), 'Paris', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1)), (pg_temp.u(111), 'Auckland', 'FR', 'EUR', 'Pacific/Auckland', pg_temp.u(1)),
       (pg_temp.u(112), 'On its own date', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1));
do $$
declare v_at text := extract(epoch from timestamptz '2029-01-31 22:30+00')::text;
begin
  perform set_config('deskilo.clock', pg_temp.u(110) || '=' || v_at || '|' || pg_temp.u(111) || '=' || v_at || '|'
    || pg_temp.u(112) || '=' || extract(epoch from timestamptz '2031-12-15 12:00+00')::text || '|', true);
end $$;
alter table public.workspaces disable trigger workspaces_keep_whole_day_rule;
-- BEGIN UPGRADE 1551_whole_day_counts_two_half_days.sql
-- a month has one rule: the one that runs keeps the old, the next one begins with the new
update public.workspaces w
   set whole_day_counts_two_from =
       (date_trunc('month', public.business_now(w.id) at time zone coalesce(nullif(w.timezone, ''), 'UTC'))
        + make_interval(months => 1))::date;
-- END UPGRADE
alter table public.workspaces enable trigger workspaces_keep_whole_day_rule;
do $$ begin perform pg_temp.act(1); end $$;
select is((select string_agg(name || ' ' || whole_day_counts_two_from, ', ' order by name collate "C") from public.workspaces where id in (pg_temp.u(110), pg_temp.u(111), pg_temp.u(112))),
  'Auckland 2029-03-01, On its own date 2032-01-01, Paris 2029-02-01', 'a business that exists gets the first day of its next month, by its own clock and zone');
select is((select whole_day_counts_two_from from public.workspaces where id = pg_temp.u(100)), (pg_temp.m(1) || '-01')::date, 'and one on today''s date the first of next month');
select is(pg_temp.said(-1), 'fee 16000, used 6, beyond 5 for 2500, screen 1500, desk 1000, office 2000, level 3000, balance -26000', 'its month before keeps its statement');
select * from finish();
rollback;
