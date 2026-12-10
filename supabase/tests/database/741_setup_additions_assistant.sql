-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3704 (configuration C3 part 2, 1141): the assistant switches the additions beside the levels. A call without them
-- plans exactly as before; an addition named false leaves its features out of the level that carried them; one named
-- true below the level it needs, or with a value that is not true or false, is a gap; the list says each one's state.
-- Rolled back.
begin;
select plan(11);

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

select ok(public.setup_levels_plan((select id from t_ws), '{"bookings": "measured"}'::jsonb)->'switch_on' ? 'kioskMode',
          'a level without additions keeps its earlier meaning: measured carries the tablet');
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

select * from finish();
rollback;
