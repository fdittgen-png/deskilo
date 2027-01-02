-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Where a price is read: the classes ahead with their price, the service's own VAT rate and whether what the person holds
-- pays them; and the class places nobody paid for, which are the sum of what every roster shows, past days included, and
-- are gone once settled. Rolled back.
begin;
select plan(37);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00009622' || lpad(n::text, 4, '0'))::uuid;
$$;
-- [p_sql] as person [n]: its answer, or the refusal's code with its reason (or its detail)
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || (case when d like '{%' then d::jsonb ->> 'reason' else nullif(d, '') end), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
-- the classes of business [p_ws] from now on as person [n] reads their prices: class, price, VAT, and whether it is covered
create function pg_temp.prices(n int, p_ws int default 101, p_from interval default '0', p_to interval default '56 days')
returns text language sql as $f$
  select pg_temp.run_as(n, format($q$
    select string_agg(concat_ws(' ', right(session_id::text, 3), price_minor, currency,
                                case when vat_charged then coalesce(trim_scale(vat_percent)::text, '?') || '%%' else 'no VAT' end,
                                case when covered then 'covered' end), ', ' order by session_id)
      from public.session_class_prices_v1(%L, %L, %L)$q$, pg_temp.u(p_ws), now() + p_from, now() + p_to))
$f$;
-- the open places as person [n] reads them: currency, places, amount and the oldest class
create function pg_temp.open_places(n int, p_ws int default 101) returns text language sql as $f$
  select pg_temp.run_as(n, format($q$
    select string_agg(concat_ws(' ', currency, places, open_minor, right(oldest_session_id::text, 3)), ', ' order by currency)
      from public.session_open_places_v1(%L)$q$, pg_temp.u(p_ws)))
$f$;
-- the same places counted over every roster the owner can open
create function pg_temp.rosters() returns text language plpgsql as $f$
declare s record; r jsonb; p jsonb; v_n jsonb := '{}'; v_sum jsonb := '{}'; c text;
begin
  for s in select id from public.sessions where workspace_id = pg_temp.u(101) order by id loop
    r := case when pg_temp.run_as(1, format('select public.session_roster_v1(%L, %L)::text', pg_temp.u(101), s.id)) like '{%'
              then pg_temp.run_as(1, format('select public.session_roster_v1(%L, %L)::text', pg_temp.u(101), s.id))::jsonb end;
    for p in select x from jsonb_array_elements(r -> 'places') x where x ->> 'open_minor' is not null loop
      c := p ->> 'currency';
      v_n := v_n || jsonb_build_object(c, coalesce((v_n ->> c)::int, 0) + 1);
      v_sum := v_sum || jsonb_build_object(c, coalesce((v_sum ->> c)::int, 0) + (p ->> 'open_minor')::int);
    end loop;
  end loop;
  return coalesce((select string_agg(concat_ws(' ', k, v_n ->> k, v_sum ->> k), ', ' order by k) from jsonb_object_keys(v_n) k), 'null');
end $f$;
-- the open places without their oldest class, to hold against the rosters
create function pg_temp.sums() returns text language sql as $f$
  select regexp_replace(pg_temp.open_places(1), ' [0-9]{3}(,|$)', '\1', 'g')
$f$;
create function pg_temp.settle(p_req int, p_booking uuid, p_how text) returns text language sql as $f$
  select left(pg_temp.run_as(1, format('select public.session_place_settle_v1(%L, %L, %L, %L)::text', pg_temp.u(101),
    pg_temp.u(p_req), p_booking, p_how)), 9)
$f$;
create function pg_temp.features(p_flags jsonb) returns void language sql as $f$
  update public.workspaces set feature_flags = feature_flags || p_flags where id = pg_temp.u(101)
$f$;
-- a read asked through an assistant of person [n]
create function pg_temp.assistant(n int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2',
    'client_id', 'claude-test', 'amr', jsonb_build_array(jsonb_build_object('method', 'oauth')))::text, true);
  begin execute p_sql into v; exception when others then v := 'ERR ' || sqlstate; end;
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 the owner; 2 Camille with a pass of ten; 3 Nora with nothing; 4 the reception (roster, check-in); 5 Paul with one class
-- left; 6 the owner of another business; 7 somebody who left
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'priceshown9622-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 7) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, default_locale) values
  (pg_temp.u(101), 'Studio Price Shown', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"invoicing": true, "standaloneInvoicing": true, "invoiceCreditNotes": true, "services": true, "sessions": true, "sessionPasses": true}',
   '{"member": ["makeReservations"], "admin": ["viewRoster", "checkInSessions", "manageReservations"]}',
   'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
   '4 avenue de Castelnau, 34120 Pézenas', 'fr'),
  (pg_temp.u(102), 'Another studio', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(6), '{"services": true, "sessions": true}',
   '{}', 'vat_registered', '', '', '', '', '', '', 'fr');
delete from public.validation_policies where workspace_id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(case when n = 6 then 102 else 101 end), pg_temp.u(n), n in (1, 6), n in (1, 4, 6),
       case when n = 7 then 'exited' else 'active' end, '2026-01-01' from generate_series(1, 7) n;
update public.profiles set display_name = 'Person ' || right(id::text, 1), street = '1 rue X', postal_code = '75001',
       city = 'Paris', country_code = 'FR' where id in (select pg_temp.u(n) from generate_series(1, 5) n);
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from) values
  (pg_temp.u(601), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01'),
  (pg_temp.u(602), pg_temp.u(101), 'Reduced 5.5 %', 5.5, 'S', false, true, '2000-01-01') on conflict do nothing;
-- the yoga names no rate of its own, the dance a reduced one
insert into public.services (id, workspace_id, name, price_cents, vat_rate_id, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yin yoga', 2000, null, 60, 'class', 12, 'on_site'),
  (pg_temp.u(302), pg_temp.u(101), 'Massage', 6000, pg_temp.u(601), 60, 'appointment', 1, 'on_site'),
  (pg_temp.u(303), pg_temp.u(101), 'Dance', 2500, pg_temp.u(602), 60, 'class', 12, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values (pg_temp.u(401), pg_temp.u(101), 'Studio 1', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values (pg_temp.u(501), pg_temp.u(101), 'Ana');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
select pg_temp.u(101), pg_temp.u(501), pg_temp.u(s) from generate_series(301, 303) s;
-- ahead: 701 yoga, 702 dance, 703 free yoga, 704 a massage, 705 yoga called off, 706 yoga in ten weeks;
-- past: 711 yoga three days ago, 712 dance forty days ago, 713 a massage, 714 yoga called off, 715 yoga priced in francs
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state,
                             offered_price_minor, currency)
select pg_temp.u(v.id), pg_temp.u(101), pg_temp.u(v.svc), pg_temp.u(501), pg_temp.u(401), date_trunc('hour', now()) + v.at,
       date_trunc('hour', now()) + v.at + interval '1 hour', case when v.svc = 302 then 1 else 12 end,
       case when v.svc = 302 then 'appointment' else 'single' end, v.state, v.price, case when v.price is not null then v.cur end
  from (values (701, 301, interval '1 day', 2000, 'EUR', 'scheduled'), (702, 303, interval '2 days', 2500, 'EUR', 'scheduled'),
               (703, 301, interval '3 days', null, 'EUR', 'scheduled'), (704, 302, interval '4 days', 6000, 'EUR', 'scheduled'),
               (705, 301, interval '5 days', 2000, 'EUR', 'cancelled'), (706, 301, interval '70 days', 2000, 'EUR', 'scheduled'),
               (711, 301, interval '-3 days', 2000, 'EUR', 'scheduled'), (712, 303, interval '-40 days', 2500, 'EUR', 'completed'),
               (713, 302, interval '-4 days', 6000, 'EUR', 'completed'), (714, 301, interval '-5 days', 2000, 'EUR', 'cancelled'),
               (715, 301, interval '-6 days', 2100, 'CHF', 'completed')) v(id, svc, at, price, cur, state);
-- the day from which appointments are charged lies after the massage of four days ago, whatever day this runs on
do $$ begin
  execute format('create or replace function public.appointment_charged_from() returns date language sql immutable as $q$ select %L::date $q$',
                 public.workspace_today(pg_temp.u(101)) - 1);
end $$;
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, category_ids, price_minor, currency)
values (pg_temp.u(901), pg_temp.u(101), 'session_pass', 'Ten classes', 10, 180, '{}', 16000, 'EUR');
insert into public.session_entitlements (workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                         state, source_kind, granted_by_member_id, grant_reason)
select pg_temp.u(101), pg_temp.u(v.who), pg_temp.u(901),
       '{"kind": "session_pass", "name": "Ten classes", "sessions": 10, "category_ids": []}'::jsonb, v.n,
       public.workspace_today(pg_temp.u(101)) - 10, public.workspace_today(pg_temp.u(101)) + 60, 'active', 'grant', pg_temp.u(201), 'welcome'
  from (values (202, 10), (205, 1)) v(who, n);

-- ── the price of a class ──
select is(pg_temp.prices(3), '701 2000 EUR 20%, 702 2500 EUR 5.5%',
          'somebody who holds nothing reads each price with its own VAT; a free class, an appointment and one called off say nothing');
select is(pg_temp.prices(3, 101, '0', '80 days'), '701 2000 EUR 20%, 702 2500 EUR 5.5%, 706 2000 EUR 20%', 'as far ahead as it is asked');
select is(pg_temp.prices(3, 101, '0', '367 days'), 'null', 'a window past a year answers nothing');
select is(pg_temp.prices(2, 101, '0', '80 days'), '701 2000 EUR 20% covered, 702 2500 EUR 5.5% covered, 706 2000 EUR 20%',
          'Camille''s pass covers the classes it is valid for, and no later one');
select is(pg_temp.prices(5), '701 2000 EUR 20% covered, 702 2500 EUR 5.5% covered', 'one class left covers whichever is booked');
select is(left(pg_temp.run_as(5, format('select public.book_session_once(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(1001),
            pg_temp.u(701), pg_temp.u(205))), 1), '{', 'Paul books with it');
select is(pg_temp.prices(5), '701 2000 EUR 20% covered, 702 2500 EUR 5.5%', 'the class it paid stays covered, the other costs its price');
select is(left(pg_temp.run_as(4, format('select public.book_session_once(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(1002),
            pg_temp.u(702), pg_temp.u(203))), 1), '{', 'the desk books Nora, who holds nothing');
select is(pg_temp.prices(3), '701 2000 EUR 20%, 702 2500 EUR 5.5%', 'her place is owed: it is not covered');
insert into public.session_entitlements (workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until, state,
                                         source_kind, granted_by_member_id, grant_reason)
select workspace_id, pg_temp.u(203), product_id, product, 10, valid_from, valid_until, 'active', 'grant', granted_by_member_id, 'later'
  from public.session_entitlements where member_id = pg_temp.u(202) and grant_reason = 'welcome';
select is(pg_temp.prices(3), '701 2000 EUR 20% covered, 702 2500 EUR 5.5%', 'a pass held since covers the next class, not the place owed');
delete from public.session_entitlements where member_id = pg_temp.u(203) and grant_reason = 'later';
do $$ begin perform pg_temp.features('{"sessionPasses": false}'); end $$;
select is(pg_temp.prices(2), '701 2000 EUR 20%, 702 2500 EUR 5.5%', 'with the passes off nothing covers a class');
do $$ begin perform pg_temp.features('{"sessionPasses": true}'); end $$;
update public.workspaces set vat_regime = 'not_subject' where id = pg_temp.u(101);
select is(pg_temp.prices(3), '701 2000 EUR no VAT, 702 2500 EUR no VAT', 'a business that charges no VAT names none');
update public.workspaces set vat_regime = 'vat_registered' where id = pg_temp.u(101);
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
update public.vat_rates set is_default = false where workspace_id = pg_temp.u(101);
select is(pg_temp.prices(3), '701 2000 EUR ?%, 702 2500 EUR 5.5%', 'without any rate the percent is not known, and not said to be zero');
update public.vat_rates set is_default = true where id = pg_temp.u(601);

-- ── who reads the prices ──
select is(pg_temp.prices(6), 'null', 'somebody of another business reads none');
select is(pg_temp.prices(7), 'null', 'nor somebody who left');
do $$ begin perform pg_temp.features('{"sessions": false}'); end $$;
select is(pg_temp.prices(2), 'null', 'with the classes off there are none');
do $$ begin perform pg_temp.features('{"sessions": true}'); end $$;
select is(pg_temp.assistant(2, format('select count(*)::text from public.session_class_prices_v1(%L, now(), now() + interval ''9 days'')',
          pg_temp.u(101))), '0', 'an assistant is told none');
select is(has_function_privilege('anon', 'public.session_class_prices_v1(uuid, timestamptz, timestamptz)', 'execute'), false,
          'nobody signed out may ask');

-- ── the open places ──
select is(pg_temp.open_places(1), 'EUR 1 2500 702', 'Nora''s place booked at the desk is the only one open');
insert into public.session_rule_versions (workspace_id, service_id, version, rules) values
  (pg_temp.u(101), pg_temp.u(301), 91, '{"no_show_cost": "nothing"}');
insert into public.session_bookings (id, workspace_id, session_id, member_id, state, rule_version) values
  (pg_temp.u(801), pg_temp.u(101), pg_temp.u(711), pg_temp.u(203), 'attended', null),
  (pg_temp.u(802), pg_temp.u(101), pg_temp.u(711), pg_temp.u(205), 'no_show', null),
  (pg_temp.u(803), pg_temp.u(101), pg_temp.u(711), pg_temp.u(202), 'no_show', 91), -- costs nothing under its rules
  (pg_temp.u(804), pg_temp.u(101), pg_temp.u(712), pg_temp.u(203), 'attended', null), -- forty days ago
  (pg_temp.u(805), pg_temp.u(101), pg_temp.u(713), pg_temp.u(203), 'attended', null), -- an appointment
  (pg_temp.u(806), pg_temp.u(101), pg_temp.u(714), pg_temp.u(203), 'booked', null), -- its class was called off
  (pg_temp.u(807), pg_temp.u(101), pg_temp.u(703), pg_temp.u(203), 'booked', null), -- free
  (pg_temp.u(808), pg_temp.u(101), pg_temp.u(715), pg_temp.u(205), 'attended', null);
select is(pg_temp.open_places(1), 'CHF 1 2100 715, EUR 4 9000 712',
          'the places of past days are among them, each currency apart, with the oldest class');
select is(pg_temp.sums(), pg_temp.rosters(), 'and they are the sum of what every roster shows');
select is(pg_temp.open_places(4), 'ERR DKN01', 'the reception, who does not manage the billing, is refused');
select is(pg_temp.open_places(2), 'ERR DKN01', 'so is a member');
select is(pg_temp.open_places(6), 'ERR DKN01', 'and the owner of another business');
select is(pg_temp.open_places(6, 102), 'null', 'who has nothing open in their own');
select is(pg_temp.assistant(1, format('select count(*)::text from public.session_open_places_v1(%L)', pg_temp.u(101))), 'ERR DKN01',
          'an assistant of the owner is refused');
select is(has_function_privilege('anon', 'public.session_open_places_v1(uuid)', 'execute'), false, 'nobody signed out may ask');

-- ── settled, they are gone ──
select is(pg_temp.settle(1101, pg_temp.u(804), 'invoice'), '{"paid_by', 'the oldest place is charged');
select is(pg_temp.open_places(1), 'CHF 1 2100 715, EUR 3 6500 711', 'one less, and the next class is the oldest');
select is(pg_temp.sums(), pg_temp.rosters(), 'as the rosters show it');
-- a pass bought with a class place, its invoice not paid yet
insert into public.session_place_purchases (workspace_id, session_id, booking_id, entitlement_id, invoice_id, request_id, amount_minor,
                                            currency, hold_until)
select pg_temp.u(101), pg_temp.u(711), pg_temp.u(803), e.id, (select paid_ref from public.session_bookings where id = pg_temp.u(804)),
       pg_temp.u(1150), 16000, 'EUR', now() + interval '1 hour' from public.session_entitlements e
 where e.member_id = pg_temp.u(202) and e.unit = 'session';
select is(pg_temp.prices(2), '701 2000 EUR 20%, 702 2500 EUR 5.5%', 'a pass still being paid covers no class');
delete from public.session_place_purchases where entitlement_id in (select id from public.session_entitlements where member_id = pg_temp.u(202));
select is(pg_temp.prices(2), '701 2000 EUR 20% covered, 702 2500 EUR 5.5% covered', 'and does without a purchase that runs');
do $$ begin perform pg_temp.run_as(1, format('select public.void_invoice(%L)::text',
  (select paid_ref from public.session_bookings where id = pg_temp.u(804)))); end $$;
select is(pg_temp.open_places(1), 'CHF 1 2100 715, EUR 4 9000 712', 'a voided invoice opens the place again');
delete from public.session_bookings where id = pg_temp.u(808);
do $$ begin
  perform pg_temp.settle(1200 + right(b.session_id::text, 2)::int * 10 + right(b.member_id::text, 1)::int, b.id, 'invoice') from public.session_bookings b
   where b.workspace_id = pg_temp.u(101) and public.session_place_open_minor(b.id) is not null;
end $$;
select is(pg_temp.open_places(1), 'null', 'with every place settled there is no row at all');
select is(pg_temp.rosters(), 'null', 'nor any open place on a roster');
do $$ begin perform pg_temp.features('{"sessions": false}'); end $$;
select is(pg_temp.open_places(1), 'ERR DKN01', 'with the classes off the read is refused');
select is((select count(*)::int from pg_proc where proname in ('session_class_prices_v1', 'session_open_places_v1') and prosecdef
             and provolatile = 's'), 2, 'both only read');

select * from finish();
rollback;
