-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The figures of the sites side by side: for every figure the sites and what is not placed are the business, per currency and
-- to the cent, and hours to the minute; a floor that moved in June and came back in July; and who may read which figure.
begin;
select plan(38);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-0063' || lpad(n::text, 8, '0'))::uuid;
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(i), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'u' || i || '@site-figures.test', '', now(), now(), now()
  from generate_series(1, 7) i;
create function pg_temp.flags() returns jsonb language sql immutable as $$
  select '{"moneyTab":true,"invoicing":true,"workspaceStatus":true,"workspaceOverview":true,"capacityKpi":true,"purchases":true,"purchaseAnalytics":true,"supplyExpenses":true,"inputVat":true,"vatManagement":true,"customRoles":true,"multiSite":true,"placeBooking":true,"levelBooking":true,"services":true,"sessions":true,"spaceRental":true,"externalRooms":true,"meetingRooms":true,"stockManagement":true}'::jsonb
$$;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags)
select pg_temp.u(9 + n), 'Site figures ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'dev', pg_temp.flags() from generate_series(1, 3) n;
-- 1 owns the business 10 and the business 12 without a site; 2 has the rights a case gives it; 5 to 7 book; 4 owns the business 11
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status)
select pg_temp.u(20 + i), pg_temp.u(10), pg_temp.u(i), i = 1, i = 1, 'active' from unnest(array[1, 2, 3, 5, 6, 7]) i;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(34), pg_temp.u(11), pg_temp.u(4), true, true, 'active'), (pg_temp.u(35), pg_temp.u(12), pg_temp.u(1), true, true, 'active');
insert into public.workspace_roles (id, workspace_id, key, permissions) values (pg_temp.u(19), pg_temp.u(10), 'reader', '{}');
insert into public.workspace_role_members (workspace_id, role_id, member_id) values (pg_temp.u(10), pg_temp.u(19), pg_temp.u(22));
do $$ begin
  if (public.default_site(pg_temp.u(10))).id is null then
    insert into public.sites (workspace_id, name, is_default) values (pg_temp.u(10), 'Main', true);
  end if;
  perform set_config('t.main', (public.default_site(pg_temp.u(10))).id::text, true);
end $$;
insert into public.expense_categories (workspace_id, code, label) select pg_temp.u(10), 'k' || i, 'K' || i from generate_series(1, 3) i;
insert into public.suppliers (id, workspace_id, supplier_number, name, status) values (pg_temp.u(91), pg_temp.u(10), '1', 'Lessor', 'active');
-- 31 Quai has the floor 41, which is at Main from 15 June to 9 July; 43 is at Main; 45 is at Old, 32, which is deleted at the end
insert into public.sites (id, workspace_id, name, is_default) values
  (pg_temp.u(31), pg_temp.u(10), 'Quai', false), (pg_temp.u(32), pg_temp.u(10), 'Old', false), (pg_temp.u(39), pg_temp.u(11), 'Abroad', false);
insert into public.levels (id, workspace_id, name, site_id) values
  (pg_temp.u(41), pg_temp.u(10), 'Ground', pg_temp.u(31)), (pg_temp.u(43), pg_temp.u(10), 'Loft', null), (pg_temp.u(45), pg_temp.u(10), 'Shed', pg_temp.u(32));
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  (pg_temp.u(51), pg_temp.u(10), pg_temp.u(41), 'A', 0, 0, 5, 5), (pg_temp.u(54), pg_temp.u(10), pg_temp.u(43), 'L', 0, 0, 5, 5),
  (pg_temp.u(55), pg_temp.u(10), pg_temp.u(41), 'Bare', 5, 0, 5, 5), (pg_temp.u(56), pg_temp.u(10), pg_temp.u(45), 'Shed', 0, 0, 5, 5);
insert into public.desks (id, workspace_id, office_id, x, y, w, h) values
  (pg_temp.u(61), pg_temp.u(10), pg_temp.u(51), 1, 1, 2, 2), (pg_temp.u(64), pg_temp.u(10), pg_temp.u(54), 1, 1, 1, 1);
insert into public.seats (id, workspace_id, desk_id, name, x, y, resource_kind) values
  (pg_temp.u(71), pg_temp.u(10), pg_temp.u(61), 'S1', 1, 1, 'seat'), (pg_temp.u(72), pg_temp.u(10), pg_temp.u(61), 'Meeting', 2, 1, 'room'),
  (pg_temp.u(74), pg_temp.u(10), pg_temp.u(64), 'S4', 1, 1, 'seat');

-- what a person is told, as text; a refusal answers its code
create function pg_temp.ask(p_who int, p_sql text) returns text language plpgsql as $$
declare v text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(p_who), 'role', 'authenticated')::text, true);
  execute p_sql into v;
  return v;
exception when others then
  return 'refused: ' || sqlstate || ' ' || sqlerrm;
end $$;
do $move$ begin
  if pg_temp.ask(1, format('select public.set_level_site(%L, %L, %L)::text', pg_temp.u(41), current_setting('t.main'), '2025-06-15')) like 'refused%'
     or pg_temp.ask(1, format('select public.set_level_site(%L, %L, %L)::text', pg_temp.u(41), pg_temp.u(31), '2025-07-10')) like 'refused%' then
    raise exception 'the floor did not move';
  end if;
end $move$;

-- the plan and the opening hours as they have been since 2025
update public.analytics_history set since = '2025-01-01' where workspace_id = pg_temp.u(10);
insert into public.analytics_history (workspace_id, since) values (pg_temp.u(10), '2025-01-01') on conflict (workspace_id) do nothing;
update public.seat_history set valid = tstzrange('2025-01-01', null, '[)') where workspace_id = pg_temp.u(10);
delete from public.opening_hours_history where workspace_id = pg_temp.u(10);
insert into public.opening_hours_history (workspace_id, open_weekdays, work_start_minutes, work_end_minutes, valid)
values (pg_temp.u(10), array[1, 2, 3, 4, 5, 6, 7], 480, 1080, tstzrange('2025-01-01', null, '[)'));

-- past rows are written as they are, only the system columns are stamped
do $stamp$ declare t text; begin
  foreach t in array array['reservations', 'reservation_charges', 'invoices', 'session_rooms', 'sessions', 'session_sale_allocations', 'stock_locations', 'stock_lots', 'stock_movements'] loop
    execute format('alter table public.%I enable always trigger zz_system_columns_stamp', t);
  end loop;
end $stamp$;
set local session_replication_role = replica;
-- a booking: number, person, kind of its place, place, when, minutes, whether it is a rental
insert into public.reservations (id, workspace_id, member_id, level_id, office_id, seat_id, starts_at, ends_at, status, rented)
select pg_temp.u(100 + n), pg_temp.u(10), pg_temp.u(20 + who), case kind when 'level' then pg_temp.u(place) end,
       case kind when 'office' then pg_temp.u(place) end, case kind when 'seat' then pg_temp.u(place) end,
       at::timestamp at time zone 'Europe/Paris', (at::timestamp + make_interval(mins => long)) at time zone 'Europe/Paris', 'completed', rental
  from (values (1, 5, 'seat', 71, '2025-05-12 09:00', 120, false), (2, 5, 'seat', 71, '2025-06-20 09:00', 120, false),
               (3, 5, 'seat', 71, '2025-07-20 09:00', 80, false), (4, 6, 'seat', 74, '2025-05-13 09:00', 180, false),
               (5, 6, 'seat', 74, '2025-06-02 09:00', 60, false), (6, 6, 'seat', 71, '2025-06-03 09:00', 60, false),
               (7, 6, 'office', 55, '2025-05-14 10:00', 120, false), (8, 7, 'level', 41, '2025-06-21 09:00', 180, true),
               (9, 7, 'level', 43, '2025-06-21 09:00', 180, true), (10, 7, 'level', 41, '2025-05-26 09:00', 180, true),
               (11, 7, 'office', 56, '2025-05-15 09:00', 60, true)) b(n, who, kind, place, at, long, rental);
-- 8 and 9 are the rental of the whole of Main as it is that day: each of its floors
insert into public.reservation_charges (id, workspace_id, reservation_id, member_id, rental_revision, unit, units, unit_fee_cents, amount_cents,
                                        vat_percent, period, description, ledger_charge_id, price_line_id, reversed_at, ledger_reversal_id)
select pg_temp.u(200 + n), pg_temp.u(10), pg_temp.u(100 + booking), pg_temp.u(27), 0, 'day', 1, cents, cents, 20, month, 'place', gen_random_uuid(),
       case when booking <> 7 then gen_random_uuid() end, case when undone then now() end, case when undone then gen_random_uuid() end
  from (values (7, 7, 1200, '2025-05', false), (8, 8, 10000, '2025-06', false), (9, 9, 5001, '2025-06', false), (10, 10, 3000, '2025-05', false),
               (11, 11, 700, '2025-05', false), (12, 8, 4444, '2025-06', true)) c(n, booking, cents, month, undone);
create function pg_temp.line(p_kind text, p_cents int, p_more jsonb default '{"vat_percent": 20}') returns jsonb language sql as $$
  select jsonb_build_object('kind', p_kind, 'label', p_kind, 'quantity', 1, 'amount_cents', p_cents) || p_more;
$$;
insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                             workspace_name, issuer_name, signature, issued_at, period, kind, voided_at)
select pg_temp.u(300 + n), pg_temp.u(10), pg_temp.u(20 + who), pg_temp.u(21), 'F' || n, 'T', lines, 0, money, 'M', 'W', 'O', 'sig', (month || '-28')::timestamptz,
       month, 'full', case when void then now() end
  from (values
    (1, 5, '2025-05', 'EUR', jsonb_build_array(pg_temp.line('overage', 2400), pg_temp.line('subscription', 9999), pg_temp.line('payment', -500)), false),
    (2, 5, '2025-06', 'EUR', jsonb_build_array(pg_temp.line('desk', 1200)), false),
    (3, 6, '2025-06', 'EUR', jsonb_build_array(pg_temp.line('overage', 1200), pg_temp.line('accessories', 300, '{}')), false),
    (4, 6, '2025-05', 'EUR', jsonb_build_array(pg_temp.line('service', 1200, jsonb_build_object('vat_percent', 20, 'reservation_charge_id', pg_temp.u(207))),
                                               pg_temp.line('level', 600), pg_temp.line('service', 60)), false),
    (5, 5, '2025-07', 'USD', jsonb_build_array(pg_temp.line('overage', 1200)), false),
    (6, 5, '2025-05', 'EUR', jsonb_build_array(pg_temp.line('overage', 7777)), true)) i(n, who, month, money, lines, void);
-- a class in the meeting room, on the floor that moves, and one in a room that is no place of the plan
insert into public.session_rooms (id, workspace_id, name, capacity, place_kind, place_id) values
  (pg_temp.u(81), pg_temp.u(10), 'Meeting', 8, 'seat', pg_temp.u(72)), (pg_temp.u(82), pg_temp.u(10), 'Park', 8, null, null);
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, occupied, capacity, origin, state)
select pg_temp.u(400 + n), pg_temp.u(10), gen_random_uuid(), gen_random_uuid(), pg_temp.u(room), at, at + interval '1 hour', tstzrange(at, at + interval '1 hour'),
       8, 'single', 'completed' from (values (1, 81, '2025-05-20 18:00+02'::timestamptz), (2, 81, '2025-06-22 18:00+02'), (3, 82, '2025-06-23 18:00+02'),
                                             (4, 81, '2025-07-20 18:00+02'), (5, 81, '2025-07-21 18:00+02')) s(n, room, at);
insert into public.session_sale_allocations (id, workspace_id, source, booking_id, session_id, service_id, kind, amount_minor, currency, day, basis, invoice_id, written_at)
select pg_temp.u(500 + n), pg_temp.u(10), 'place', gen_random_uuid(), pg_temp.u(400 + n), gen_random_uuid(), 'use', minor, money, '2025-05-01', 'sale',
       gen_random_uuid(), '2025-05-01' from (values (1, 2000, 'EUR'), (2, 1500, 'EUR'), (3, 500, 'EUR'), (4, 700, 'USD'), (5, 1, 'EUR')) a(n, minor, money);
-- 201 stands at Quai as a whole; 202 inside it stands in the loft, and 203 inside that; 204 says nothing; 209 stands for the place goods come from
insert into public.stock_locations (id, workspace_id, parent_id, kind, code, name, address_path, stands_kind, stands_id) values
  (pg_temp.u(201), pg_temp.u(10), null, 'warehouse', 'Q', 'Q', 'Q', 'site', pg_temp.u(31)),
  (pg_temp.u(202), pg_temp.u(10), pg_temp.u(201), 'bin', 'L', 'L', 'L', 'office', pg_temp.u(54)),
  (pg_temp.u(203), pg_temp.u(10), pg_temp.u(202), 'bin', 'B', 'B', 'B', null, null), (pg_temp.u(204), pg_temp.u(10), null, 'warehouse', 'N', 'N', 'N', null, null);
insert into public.stock_lots (id, workspace_id, item_id, lot_code, cost_state, total_cost_minor, quantity_received) values
  (pg_temp.u(211), pg_temp.u(10), pg_temp.u(210), 'known', 'known', 1000, 3), (pg_temp.u(212), pg_temp.u(10), pg_temp.u(210), 'open', 'unknown', 0, 1);
insert into public.stock_movements (id, workspace_id, item_id, lot_id, from_location_id, to_location_id, quantity, entered_unit, entered_quantity, occurred_at, reason, request_id, line_no)
select pg_temp.u(220 + n), pg_temp.u(10), pg_temp.u(210), pg_temp.u(lot),
       case when a = 209 then (select l.id from public.stock_locations l join public.stock_location_kinds k on k.key = l.kind and k.virtual
                                where l.workspace_id = pg_temp.u(10) order by l.kind limit 1) else pg_temp.u(a) end, pg_temp.u(b), q, 'piece', q, '2025-05-01', 'receipt', gen_random_uuid(), 1
  from (values (1, 211, 209, 201, 2), (2, 211, 209, 204, 1), (3, 211, 201, 203, 1), (4, 212, 209, 201, 1)) m(n, lot, a, b, q);
set local session_replication_role = origin;

-- one approved bill of one operating line
create function pg_temp.bill(p_category text, p_day date, p_net int, p_place jsonb default '{}', p_money text default 'EUR') returns void language plpgsql as $$
declare v_said text;
begin
  v_said := pg_temp.ask(1, format('select public.save_purchase_draft_v1(%L, %L, 0, %L::jsonb)', pg_temp.u(10), gen_random_uuid(),
    jsonb_build_object('kind', 'bill', 'supplier_id', pg_temp.u(91), 'category', p_category, 'original_reference', gen_random_uuid()::text,
      'original_date', p_day, 'due_on', p_day + 30, 'payer_kind', 'unpaid',
      'lines', jsonb_build_array(jsonb_build_object('description', 'Line', 'gross_cents', p_net, 'net_cents', p_net, 'tax_cents', 0,
        'tax_rate_percent', 0, 'recoverable_tax_cents', 0, 'nonrecoverable_tax_cents', 0, 'recognition_kind', 'operating') || p_place))));
  if v_said like 'refused%' then raise exception '%', v_said; end if;
  update public.purchase_documents set state = 'approved', decided_by_member_id = pg_temp.u(21), decided_at = now()
   where id = (v_said::jsonb ->> 'purchase_id')::uuid;
  -- an old bill in dollars, without the rate a new one asks for
  set local session_replication_role = replica;
  update public.purchase_documents set currency = p_money where id = (v_said::jsonb ->> 'purchase_id')::uuid;
  set local session_replication_role = origin;
end $$;
create function pg_temp.at_office(p_office int) returns jsonb language sql as $$
  select jsonb_build_object('resource_kind', 'office', 'resource_id', pg_temp.u(p_office));
$$;
do $bills$ begin
  if pg_temp.ask(1, format('select public.save_cost_allocation_rule_v1(%L, null, 0, %L::jsonb, %L)', pg_temp.u(10), jsonb_build_object(
       'category', 'K2', 'effective_from', '2025-01-01', 'basis', 'Halves', 'weights', jsonb_build_array(
         jsonb_build_object('resource_kind', 'site', 'weight', 1, 'resource_id', current_setting('t.main')),
         jsonb_build_object('resource_kind', 'site', 'weight', 1, 'resource_id', pg_temp.u(31)))), gen_random_uuid())) like 'refused%' then raise exception 'no rule'; end if;
  perform pg_temp.bill('K1', '2025-05-20', 1000, pg_temp.at_office(51));
  perform pg_temp.bill('K1', '2025-05-22', 33);
  perform pg_temp.bill('K1', '2025-06-14', 7, pg_temp.at_office(51));
  perform pg_temp.bill('K1', '2025-06-15', 100, pg_temp.at_office(51));
  perform pg_temp.bill('K2', '2025-06-20', 1001);
  perform pg_temp.bill('K1', '2025-07-20', 5, pg_temp.at_office(51));
  perform pg_temp.bill('K1', '2025-07-21', 77, pg_temp.at_office(54), 'USD');
end $bills$;
do $$ begin
  if pg_temp.ask(1, format('with x as (delete from public.sites where id = %L returning 1) select count(*)::text from x', pg_temp.u(32))) <> '1' then raise exception 'not deleted'; end if;
end $$;

create function pg_temp.figures(p_from text, p_to text default null, p_who int default 1, p_business int default 10) returns text language sql as $$
  select pg_temp.ask(p_who, format('select public.site_figures_v1(%L, %L, %L)', pg_temp.u(p_business), p_from, coalesce(p_to, p_from)));
$$;
-- one figure in words: per currency each site by its number, what is not placed, and the whole
create function pg_temp.told(p_answer text, p_figure text) returns text language sql as $$
  select string_agg(coalesce(p ->> 'currency' || ' ', '')
           || coalesce((select string_agg(x.site || ' ' || x.amount || ', ' , '' order by x.site collate "C")
                          from (select case when s ->> 'site_id' = current_setting('t.main') then 'main' else ltrim(right(s ->> 'site_id', 8), '0') end as site,
                                       s ->> 'amount' as amount from jsonb_array_elements(p -> 'sites') s) x), '')
           || 'none ' || (p ->> 'not_placed') || ' = ' || (p ->> 'total'), '; ' order by p ->> 'currency')
    from jsonb_array_elements(p_answer::jsonb -> 'figures' -> p_figure -> 'parts') p;
$$;

-- ----- each figure of each month, worked out by hand
select is(pg_temp.told(pg_temp.figures('2025-05'), 'bookings'), 'EUR 31 3000, none 500 = 3500',
  'May: the usage of a person who only came to Quai and the booked room stand there; a month at two sites is not placed; net');
select is(pg_temp.told(pg_temp.figures('2025-06'), 'bookings'), 'EUR main 1000, none 1000 = 2000', 'June: the floor is at Main, and so is the table on it');
select is(pg_temp.told(pg_temp.figures('2025-07'), 'bookings'), 'USD 31 1000, none 0 = 1000', 'July: the floor is back, and dollars are a figure of their own');
select is(pg_temp.told(pg_temp.figures('2025-05'), 'rentals') || ' | ' || pg_temp.told(pg_temp.figures('2025-06'), 'rentals'),
  'EUR 31 3000, 32 700, none 0 = 3700 | EUR main 15001, none 0 = 15001',
  'a deleted site keeps its rentals; the rental of a whole site is that of its floors on that day; an undone charge counts nowhere');
select is(pg_temp.told(pg_temp.figures('2025-05', '2025-07'), 'classes'), 'EUR 31 2001, main 1500, none 500 = 4001; USD 31 700, none 0 = 700',
  'a class in a meeting room is at the site of its day; a room that is no place of the plan is not placed');
select is(pg_temp.told(pg_temp.figures('2025-05'), 'costs') || ' | ' || pg_temp.told(pg_temp.figures('2025-06'), 'costs') || ' | ' || pg_temp.told(pg_temp.figures('2025-07'), 'costs'),
  'EUR 31 1000, none 33 = 1033 | EUR 31 508, main 600, none 0 = 1108 | EUR 31 5, none 0 = 5; USD main 77, none 0 = 77',
  'costs stand at the site of the day of each line, and the odd cent of a rule at one of them');
select is(pg_temp.told(pg_temp.figures('2025-05'), 'hours') || ' | ' || pg_temp.told(pg_temp.figures('2025-06'), 'hours') || ' | ' || pg_temp.told(pg_temp.figures('2025-07'), 'hours'),
  '31 18000, main 10800, none 0 = 28800 | 31 3600, main 32400, none 0 = 36000 | 31 4800, none 0 = 4800',
  'the used hours in seconds: a rented floor counts for each seat on it, and an hour and twenty minutes stay so');
select is(pg_temp.told(pg_temp.figures('2025-05'), 'room_hours') || ' | ' || pg_temp.told(pg_temp.figures('2025-06'), 'room_hours'),
  '31 18000, 32 3600, none 0 = 21600 | main 10800, none 0 = 10800', 'the hours of the offices without a seat stand apart, those of a deleted site under it');
select is(pg_temp.told(pg_temp.figures('2025-05'), 'goods'), 'EUR 31 333, main 334, none 333 = 1000',
  'goods stand where their place stands, also inside a linked one; the parts of a lot are its rounded value');
select is(pg_temp.told(pg_temp.figures('2025-05'), 'goods'), pg_temp.told(pg_temp.figures('2025-07'), 'goods'), 'the goods are those of today, whatever the period');
select is((select string_agg(f.key || ' ' || (f.value ->> 'partly'), ', ' order by f.key) from jsonb_each(pg_temp.figures('2025-06')::jsonb -> 'figures') f),
  'bookings true, classes false, costs false, goods true, hours false, rentals false, room_hours false', 'a line without a net and goods without a cost are said');

-- ----- three months one by one are the three months in one
create function pg_temp.flat(p_answer text) returns table (figure text, currency text, site text, amount numeric) language sql as $$
  select f.key, p ->> 'currency', x.site, x.amount
    from jsonb_each(p_answer::jsonb -> 'figures') f cross join lateral jsonb_array_elements(f.value -> 'parts') p
   cross join lateral (select s ->> 'site_id', (s ->> 'amount')::numeric from jsonb_array_elements(p -> 'sites') s
                       union all select 'none', (p ->> 'not_placed')::numeric union all select 'whole', (p ->> 'total')::numeric) x(site, amount)
   where f.key <> 'goods' and x.amount <> 0;
$$;
select is_empty($q$
  with months as (select figure, currency, site, sum(amount) as amount
                    from unnest(array['2025-05', '2025-06', '2025-07']) m cross join lateral pg_temp.flat(pg_temp.figures(m)) group by 1, 2, 3),
       whole as (select * from pg_temp.flat(pg_temp.figures('2025-05', '2025-07')))
  (select * from months except select * from whole) union all (select * from whole except select * from months)
$q$, 'May, June and July one by one are the three months in one, for every figure, currency and site');
select is_empty($q$
  select figure, currency from pg_temp.flat(pg_temp.figures('2025-05', '2025-07')) group by 1, 2
  having sum(amount) filter (where site <> 'whole') is distinct from coalesce(sum(amount) filter (where site = 'whole'), 0)
$q$, 'the sites and what is not placed are the whole, for every figure and currency');

-- ----- and the whole is the figure of the business as it is read today
create function pg_temp.whole(p_figure text, p_from text, p_to text, p_money text default 'EUR') returns numeric language sql as $$
  select (p ->> 'total')::numeric from jsonb_array_elements(pg_temp.figures(p_from, p_to)::jsonb -> 'figures' -> p_figure -> 'parts') p
   where coalesce(p ->> 'currency', 'EUR') = p_money;
$$;
create function pg_temp.kpi(p_name text, p_from text, p_to text) returns jsonb language sql as $$
  select pg_temp.ask(1, format('select public.%I(%L, %L, %L)', p_name, pg_temp.u(10), p_from, p_to))::jsonb;
$$;
create function pg_temp.kinds(p_from text, p_to text) returns numeric language sql as $$
  select sum((k ->> 'net_minor')::numeric) from jsonb_array_elements(pg_temp.kpi('kpi_sales_quality', p_from, p_to) -> 'revenue' -> 'kinds') k
   where k ->> 'kind' in ('overage', 'accessories', 'level', 'office', 'desk');
$$;
select is(pg_temp.whole('bookings', '2025-05', '2025-06'), pg_temp.kinds('2025-05', '2025-06') + 1000,
  'bookings are the usage and the supplements of the sales by kind, and the booked room of 10.00 net');
select is(pg_temp.whole('rentals', '2025-05', '2025-07'),
  (select sum(c.amount_cents)::numeric from public.reservation_charges c join public.reservations r on r.id = c.reservation_id and r.rented
    where c.workspace_id = pg_temp.u(10) and c.reversed_at is null and c.period between '2025-05' and '2025-07'), 'rentals are what the rentals were charged');
select is((select string_agg((c ->> 'currency') || (c ->> 'value_minor'), ' ' order by c ->> 'currency')
             from jsonb_array_elements(pg_temp.kpi('kpi_session_sales', '2025-05-01 00:00+02', '2025-08-01 00:00+02') -> 'currencies') c),
  'EUR' || pg_temp.whole('classes', '2025-05', '2025-07') || ' USD' || pg_temp.whole('classes', '2025-05', '2025-07', 'USD'), 'classes are the value of the classes, per currency');
select is((pg_temp.kpi('kpi_cost_allocation', '2025-05', '2025-07') ->> 'operating_costs_minor')::numeric,
  pg_temp.whole('costs', '2025-05', '2025-07') + pg_temp.whole('costs', '2025-05', '2025-07', 'USD'), 'costs are the operating costs');
select is(array[(k ->> 'reserved_seat_hours')::numeric, (k ->> 'reserved_room_hours')::numeric],
  array[round(pg_temp.whole('hours', '2025-05', '2025-07') / 3600, 2), round(pg_temp.whole('room_hours', '2025-05', '2025-07') / 3600, 2)],
  'the hours are the reserved seat hours and the reserved hours of rooms')
  from pg_temp.kpi('kpi_seat_capacity', '2025-05-01 00:00+02', '2025-08-01 00:00+02') k;
select is((pg_temp.ask(1, format('select public.stock_valuation_v1(%L)', pg_temp.u(10)))::jsonb ->> 'known_total_minor')::numeric, pg_temp.whole('goods', '2025-05', '2025-05'),
  'the goods are the value of the stock');

-- ----- the sites, the days before the upgrade, the period
select is((select string_agg((s ->> 'name') || case when (s ->> 'gone')::boolean then ' gone' else '' end, ', ' order by s ->> 'name' collate "C")
             from jsonb_array_elements(pg_temp.figures('2025-05')::jsonb -> 'sites') s where s ->> 'id' <> current_setting('t.main')), 'Old gone, Quai', 'a deleted site stands with its name while it had something');
select is((select count(*)::int from jsonb_array_elements(pg_temp.figures('2025-07')::jsonb -> 'sites') s where (s ->> 'gone')::boolean), 0, 'and not where it had nothing');
select is(pg_temp.figures('2025-05')::jsonb -> 'taken_over_on', 'null'::jsonb, 'a floor made since names no day of an upgrade');
update public.level_sites set taken_over = true where floor_id = pg_temp.u(43);
select is(pg_temp.figures('2025-05')::jsonb ->> 'taken_over_on', public.workspace_today(pg_temp.u(10))::text, 'a period before the sites were kept says since when they are');
select is(pg_temp.figures('2099-01')::jsonb -> 'taken_over_on', 'null'::jsonb, 'a period after it does not');
select is((pg_temp.figures('2025-05')::jsonb ->> 'not_over') || (pg_temp.figures('2099-01')::jsonb ->> 'not_over'), 'falsetrue', 'a period that is not over says so');
select is(array[pg_temp.figures('2025-06', '2025-05'), pg_temp.figures('June'), pg_temp.figures('2024-01', '2025-06')],
  array['refused: DKO14 the figures of the sites ask for whole months, the first not after the last',
        'refused: DKO14 the figures of the sites ask for whole months, the first not after the last', 'refused: DKO14 the period is too long'], 'a period that is none is refused');

-- ----- another business, and one without a site
select is(pg_temp.figures('2025-05', null, 1, 11) like 'refused: DKN01%' and pg_temp.figures('2025-05', null, 4) like 'refused: DKN01%', true, 'nobody reads another business');
select is((select count(*)::int from pg_temp.flat(pg_temp.figures('2025-05', '2025-07', 4, 11))), 0, 'and nothing of one business stands in the other');
do $bare$ begin
  set local session_replication_role = replica;
  delete from public.level_sites where workspace_id = pg_temp.u(12);
  delete from public.sites where workspace_id = pg_temp.u(12);
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name, issuer_name, signature, issued_at, period, kind)
  values (pg_temp.u(390), pg_temp.u(12), pg_temp.u(35), pg_temp.u(35), 'F1', 'T', jsonb_build_array(pg_temp.line('overage', 1200)), 0, 'EUR', 'M', 'W', 'O', 'sig', now(), '2025-05', 'full');
  set local session_replication_role = origin;
end $bare$;
select is(pg_temp.told(pg_temp.figures('2025-05', null, 1, 12), 'bookings') || (pg_temp.figures('2025-05', null, 1, 12)::jsonb ->> 'sites'), 'EUR none 1000 = 1000[]',
  'a business without a site has its figures, and all of it is not placed');

-- ----- who may read which figure: exactly whoever reads it for the whole business
create function pg_temp.today(p_who int) returns text language plpgsql as $$
declare v text[] := '{}'; f text; q text;
begin
  for f, q in select * from (values
      ('bookings', format('select public.kpi_sales_quality(%L, ''2025-05'', ''2025-05'')', pg_temp.u(10))),
      ('classes', format('select public.kpi_session_sales(%L, ''2025-05-01'', ''2025-06-01'')', pg_temp.u(10))),
      ('costs', format('select public.kpi_cost_allocation(%L, ''2025-05'', ''2025-05'')', pg_temp.u(10))),
      ('goods', format('select public.stock_valuation_v1(%L)', pg_temp.u(10))),
      ('hours', format('select public.kpi_seat_capacity(%L, ''2025-05-01'', ''2025-06-01'')', pg_temp.u(10))),
      ('rentals', format('select public.space_rental_gate(%L, null)', pg_temp.u(10)))) x(f, q) loop
    if coalesce(pg_temp.ask(p_who, q), '') not like 'refused%' then v := v || f; end if;
  end loop;
  return array_to_string(v, ',');
end $$;
create function pg_temp.seen(p_who int) returns text language sql as $$
  select case when a like 'refused: DKN01%' then '' when a like 'refused%' then a
              else (select string_agg(k, ',' order by k) from jsonb_object_keys(a::jsonb -> 'figures') k where k <> 'room_hours') end
    from pg_temp.figures('2025-05', null, p_who) a;
$$;
create function pg_temp.differs() returns text language plpgsql as $$
declare r text[] := array['viewAnalytics', 'viewFinances', 'manageBilling', 'viewStock', 'manageStock', 'managePurchases']; v text := ''; n int; f text;
begin
  for n in 0..63 loop
    update public.workspace_roles set permissions = (select coalesce(array_agg(r[i]), '{}') from generate_series(1, 6) i where n & (1 << (i - 1)) <> 0) where id = pg_temp.u(19);
    if pg_temp.seen(2) is distinct from pg_temp.today(2) then v := v || n || ': ' || pg_temp.seen(2) || ' <> ' || pg_temp.today(2) || '; '; end if;
  end loop;
  update public.workspace_roles set permissions = r where id = pg_temp.u(19);
  for f in select * from unnest(array['workspaceStatus', 'spaceRental', 'moneyTab', 'workspaceOverview', 'sessions', 'purchaseAnalytics', 'capacityKpi', 'stockManagement']) loop
    update public.workspaces set feature_flags = pg_temp.flags() || jsonb_build_object(f, false) where id = pg_temp.u(10);
    if pg_temp.seen(2) is distinct from pg_temp.today(2) or pg_temp.seen(2) = 'bookings,classes,costs,goods,hours,rentals' then v := v || f || ': ' || pg_temp.seen(2) || ' <> ' || pg_temp.today(2) || '; '; end if;
  end loop;
  update public.workspaces set feature_flags = pg_temp.flags() where id = pg_temp.u(10);
  return v;
end $$;
select is(pg_temp.differs(), '', 'with every mix of the rights and with each function off, a figure is there exactly for whoever reads it for the business');
select is(pg_temp.seen(2), 'bookings,classes,costs,goods,hours,rentals', 'with all of them all six are there');
update public.workspace_roles set permissions = array['viewAnalytics'] where id = pg_temp.u(19);
select is((select string_agg(k, ',' order by k) from jsonb_object_keys(pg_temp.figures('2025-05', null, 2)::jsonb -> 'figures') k), 'hours,room_hours', 'one right alone shows its figure and no word of another');
select is((select string_agg(s ->> 'name', ',' order by s ->> 'name' collate "C") from jsonb_array_elements(pg_temp.figures('2025-06', null, 2)::jsonb -> 'sites') s where (s ->> 'gone')::boolean), null, 'nor a deleted site that only had what is not shown');
select is(pg_temp.figures('2025-05', null, 3), 'refused: DKN01 not allowed to read the figures of the sites', 'a member without any of the rights is refused');
select is(pg_temp.figures('June', null, 3), 'refused: DKN01 not allowed to read the figures of the sites', 'before anything else is said');
update public.workspaces set feature_flags = pg_temp.flags() || '{"multiSite": false}' where id = pg_temp.u(10);
select is(pg_temp.figures('2025-05'), 'refused: DKN01 not allowed to read the figures of the sites', 'without the sites there are no figures of them');
update public.workspaces set feature_flags = pg_temp.flags() where id = pg_temp.u(10);
do $$ begin perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'client_id', 'x')::text, true); end $$;
select throws_ok(format('select public.site_figures_v1(%L, ''2025-05'', ''2025-05'')', pg_temp.u(10)), 'DKN01', null, 'an assistant reads none of it, as with the other figures of money');
select ok(not has_function_privilege('anon', 'public.site_figures_v1(uuid,text,text)', 'execute')
          and not has_function_privilege('authenticated', 'public.site_figures_open(uuid)', 'execute')
          and not has_function_privilege('authenticated', 'public.kpi_sales_lines(uuid,text,text)', 'execute')
          and not has_function_privilege('authenticated', 'public.kpi_capacity_open(uuid,timestamptz,timestamptz)', 'execute')
          and not has_function_privilege('authenticated', 'public.booking_floors(uuid,uuid[])', 'execute'), 'only a signed-in person asks, and only for the answer');

select * from finish();
rollback;
