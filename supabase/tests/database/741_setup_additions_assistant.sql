-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The assistant switches the additions beside the levels: a level brings its own features only, an addition is switched
-- by its name; one named true below the level it needs, without the feature it rests on, or with a value that is not
-- true or false, is a gap; the list says each one's state. A preset brings its additions, leaves a business without
-- places without them, and gives way to what the caller names. A gap the business already has blocks nothing.
-- Rolled back.
begin;
select plan(29);

-- its own business, never one found by name: the replay starts empty
create temp table t_ws on commit drop as select '00000000-0000-4000-8000-000000370401'::uuid as id;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('00000000-0000-4000-8000-000000370402', '00000000-0000-0000-0000-000000000000', 'authenticated',
        'authenticated', 'c3704@deskilo.test', '', now(), now(), now());
-- bookings at simple and nothing of the tablet
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
values ((select id from t_ws), 'C3 additions 3704', 'FR', 'EUR', 'Europe/Paris', '00000000-0000-4000-8000-000000370402',
        '{"placeBooking": true, "kioskMode": false, "qrBadges": false, "nfcBadges": false, "badgeSignIn": false,
          "kioskMemberPhotos": false, "kioskEnrolment": false}');

select ok('door_tablet' = any (public.setup_level_arguments()), 'each addition is an argument');

select ok(not (public.setup_levels_plan((select id from t_ws), '{"bookings": "measured"}'::jsonb)->'switch_on' ? 'kioskMode'),
          'measured brings its own features, and no tablet');
select ok(not (public.setup_levels_plan((select id from t_ws), '{"bookings": "measured", "door_tablet": false}'::jsonb)
                 ->'switch_on' ? 'kioskMode'),
          'measured without the tablet leaves it off');
create or replace function pg_temp.addition_gap(p_args jsonb) returns jsonb language sql as $$
  select g from jsonb_array_elements(public.setup_levels_plan((select id from t_ws), p_args)->'gaps') g
   where g->>'addition' = 'door_tablet'
$$;
select ok(public.setup_levels_plan((select id from t_ws), '{"bookings": "simple", "door_tablet": true}'::jsonb)
            ->'switch_on' ? 'kioskMode', 'the tablet is switched on at simple');
select is(pg_temp.addition_gap('{"bookings": "simple", "door_tablet": true}'::jsonb), null, 'and is no gap there');
select is(pg_temp.addition_gap('{"bookings": "none", "door_tablet": true}'::jsonb)->'needs'->>'level', 'simple',
          'below the level it needs it is a gap, naming the level');
select is(pg_temp.addition_gap('{"bookings": "simple", "door_tablet": "yes"}'::jsonb)->>'needs', 'true or false',
          'a value that is not true or false is a gap');

select is((select e->>'state' from jsonb_array_elements(public.setup_current_additions(
             jsonb_build_object('kioskMode', true, 'qrBadges', false), null)) e where e->>'addition' = 'door_tablet'),
          'partial', 'some of its features on: partial');
select is((select e->>'state' from jsonb_array_elements(public.setup_current_additions('{}'::jsonb, null)) e
            where e->>'addition' = 'stock'), 'off', 'none on: off');

select throws_ok($$ select public.setup_levels_plan((select id from t_ws), '{"preset": "everything"}'::jsonb) $$,
  'DKS02', 'unknown preset', 'an unknown preset is refused with DKS02');
select is(public.mcp_outcome_of('DKS02', 'unknown level')->>'code', 'invalid_arguments',
  'the assistant reads DKS02 as invalid_arguments');

-- two businesses that differ in one thing: the first books places, the second does not
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
select x.id::uuid, x.name, 'FR', 'EUR', 'Europe/Paris', '00000000-0000-4000-8000-000000370402', x.flags::jsonb
  from (values
    ('00000000-0000-4000-8000-000000370411', 'By name, with places', '{"placeBooking": true, "sessions": false}'),
    ('00000000-0000-4000-8000-000000370412', 'By name, a salon', '{"placeBooking": false, "sessions": false}')
  ) x(id, name, flags);
-- what the plan of [p_args] switches on, and its gaps
create or replace function pg_temp.on_of(p_id text, p_args text) returns jsonb language sql as $$
  select public.setup_levels_plan(('00000000-0000-4000-8000-000000370' || p_id)::uuid, p_args::jsonb)->'switch_on'
$$;
create or replace function pg_temp.gaps_of(p_id text, p_args text) returns jsonb language sql as $$
  select public.setup_levels_plan(('00000000-0000-4000-8000-000000370' || p_id)::uuid, p_args::jsonb)->'gaps'
$$;

select ok(pg_temp.on_of('412', '{"money": "invoices"}') ? 'standaloneInvoicing', 'money at invoices plans invoices');
select ok(not pg_temp.on_of('412', '{"money": "invoices"}')
              ?| array['sessions', 'sessionPasses', 'counterReceipts', 'customerQuotes', 'salesOrders', 'subscriptionInvoices'],
          'and no class, no till, no quote, no order and no membership');
select ok(pg_temp.on_of('412', '{"money": "invoices", "till": true}') ? 'counterReceipts', 'the till is switched on by its name');
select ok(not pg_temp.on_of('412', '{"community": "organised"}') ?| array['clientRecords', 'employees', 'memberAbsences'],
          'a business with a board gets no client records and no staff');
select ok(pg_temp.on_of('412', '{"client_records": true, "staff": true}') ?& array['clientRecords', 'employees', 'memberAbsences'],
          'each is switched on by its name');
select is(pg_temp.gaps_of('412', '{"client_records": true, "staff": true}'), '[]'::jsonb, 'and neither needs anything first');
select ok(not pg_temp.on_of('412', '{"preset": "complet"}') ?| array['placeBooking', 'kioskMode', 'carnets', 'guestPasses'],
          'a quick start on a business without places plans no places and nothing for them');
select ok(pg_temp.on_of('412', '{"preset": "complet"}') ?& array['stockManagement', 'subscriptionInvoices', 'multiSite',
                                                                  'clientRecords', 'employees', 'memberAbsences'],
          'and its other additions');
select is(pg_temp.gaps_of('412', '{"preset": "complet"}'), '[]'::jsonb, 'without a gap');
select ok(pg_temp.on_of('412', '{"preset": "complet", "carnets": true}') ? 'carnets', 'an addition the caller names wins there');
select ok(pg_temp.on_of('412', '{"preset": "complet", "bookings": "simple"}') ? 'placeBooking',
          'and so do bookings the caller names');
select ok(pg_temp.on_of('411', '{"preset": "complet"}') ?& array['kioskMode', 'carnets', 'guestPasses', 'meetingRooms'],
          'with places it plans places, the tablet, the carnets and the guest passes');
select ok(not pg_temp.on_of('411', '{"preset": "complet", "carnets": false}') ? 'carnets',
          'a quick start with carnets named false leaves them out');
select is(pg_temp.gaps_of('411', '{"preset": "complet", "bookings": "none"}'), '[]'::jsonb,
          'an addition only the preset brings is left out, not a gap, below the level it needs');
select is(pg_temp.gaps_of('412', '{"money": "statements", "teachers": true}'),
          '[{"addition": "teachers", "needs": {"feature": "sessions"}}]'::jsonb,
          'the rooms of the teachers without the classes are a gap naming them');
select is(pg_temp.gaps_of('412', '{"money": "statements", "teachers": true, "sessions": true}'), '[]'::jsonb,
          'with the classes they are none');
select is((select e->>'level' from jsonb_array_elements(public.setup_current_levels(
             (select jsonb_object_agg(f, true)
                from jsonb_array_elements(public.setup_level_catalogue()->'processes') p,
                     jsonb_array_elements(p->'levels') l, jsonb_array_elements_text(l->'features') f
               where p->>'process' = 'money') || '{"sessions": false}'::jsonb, 'FR')) e where e->>'process' = 'money'),
          'invoices', 'a business with invoices and without classes reads as invoices');
-- the business notes expenses while its money page is off: a gap from before
update public.workspaces set feature_flags = feature_flags || (
  select jsonb_object_agg(f, true) from jsonb_array_elements(public.setup_level_catalogue()->'processes') p,
         jsonb_array_elements(p->'levels') l, jsonb_array_elements_text(l->'features') f
   where p->>'process' = 'purchases' and l->>'level' = 'expenses') || '{"moneyTab": false}'::jsonb
 where id = '00000000-0000-4000-8000-000000370412';
select is(pg_temp.gaps_of('412', '{"presentation": "public"}'), '[]'::jsonb,
          'a gap the business already has keeps it from no other choice');

select * from finish();
rollback;
