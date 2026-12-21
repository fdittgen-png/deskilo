-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The setup assistant offers the door tablet to a business with sessions on, places or not (1249): the catalogue names
-- sessions as the stand-in for bookings at "simple", and setup_levels_plan reads it as the app's planner does. A
-- business with neither still gets the gap naming the level; a level change that switches sessions off brings the gap
-- back. The terminal's registry default is off, as an unchosen kioskMode already resolved. Rolled back.
begin;
select plan(9);

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('00000000-0000-4000-8000-000000944001', '00000000-0000-0000-0000-000000000000', 'authenticated',
        'authenticated', 'door-setup-944@deskilo.test', '', now(), now(), now());
-- its own businesses, never ones found by name: a pure studio, one with neither places nor sessions, and a mixed one
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  ('00000000-0000-4000-8000-000000944011', 'Door setup studio 944', 'FR', 'EUR', 'Europe/Paris',
   '00000000-0000-4000-8000-000000944001',
   '{"placeBooking": false, "services": true, "sessions": true, "kioskMode": false, "qrBadges": false,
     "nfcBadges": false, "badgeSignIn": false, "kioskMemberPhotos": false, "kioskEnrolment": false}'),
  ('00000000-0000-4000-8000-000000944012', 'Door setup neither 944', 'FR', 'EUR', 'Europe/Paris',
   '00000000-0000-4000-8000-000000944001',
   '{"placeBooking": false, "services": true, "sessions": false, "kioskMode": false}'),
  ('00000000-0000-4000-8000-000000944013', 'Door setup mixed 944', 'FR', 'EUR', 'Europe/Paris',
   '00000000-0000-4000-8000-000000944001',
   '{"placeBooking": true, "services": true, "sessions": true, "kioskMode": false}');

-- the door tablet's gap in the plan of [p_ws] for [p_args]; null when there is none
create or replace function pg_temp.door_gap(p_ws uuid, p_args jsonb) returns jsonb language sql as $$
  select g from jsonb_array_elements(public.setup_levels_plan(p_ws, p_args)->'gaps') g
   where g->>'addition' = 'door_tablet'
$$;

select is((select a->>'or_feature' from jsonb_array_elements(public.setup_level_catalogue()->'additions') a
            where a->>'addition' = 'door_tablet'), 'sessions',
          'the catalogue names sessions as the door tablet''s stand-in for its level');

select is(pg_temp.door_gap('00000000-0000-4000-8000-000000944011', '{"door_tablet": true}'), null,
          'a pure studio, sessions on and places off, is offered the door tablet');
select ok(public.setup_levels_plan('00000000-0000-4000-8000-000000944011', '{"door_tablet": true}')
            ->'switch_on' ? 'kioskMode', 'and the plan switches its terminal on');
select ok(not (public.setup_levels_plan('00000000-0000-4000-8000-000000944011', '{"door_tablet": true}')
                 ->'switch_on' ? 'placeBooking'), 'without switching places on');

select is(pg_temp.door_gap('00000000-0000-4000-8000-000000944012', '{"door_tablet": true}')->'needs'->>'level',
          'simple', 'with neither places nor sessions the door tablet is a gap naming bookings at simple');

select is(pg_temp.door_gap('00000000-0000-4000-8000-000000944013', '{"door_tablet": true}'), null,
          'a business with places and sessions is offered the door tablet');

-- money at statements switches the invoices level off, sessions with it: off wins, as in the app's planner
select is(pg_temp.door_gap('00000000-0000-4000-8000-000000944011', '{"money": "statements", "door_tablet": true}')
            ->'needs'->>'level', 'simple', 'a level change that switches sessions off brings the gap back');

select is((public.feature_registry()->'kioskMode'->>'default')::boolean, false,
          'the terminal''s registry default is off');
select is(public.feature_raw('{}'::jsonb, 'kioskMode'), false, 'an unchosen terminal stays off');

select * from finish();
rollback;
