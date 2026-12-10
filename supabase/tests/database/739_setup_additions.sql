-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3704 (configuration C3, 1139): the setup level catalogue lists the six additions beside the levels, says it is
-- catalogue version 2, and keeps each level's earlier meaning, so the server and the assistant switch on what they did:
-- `measured` still carries the door tablet, money `invoices` the four money additions, purchases `full` the stock.
-- Rolled back.
begin;
select plan(7);

select is(public.setup_level_catalogue() ->> 'catalogue_version', '2', 'the catalogue is version 2, with additions');
select is((select array_agg(a ->> 'addition' order by a ->> 'addition')
             from jsonb_array_elements(public.setup_level_catalogue() -> 'additions') a),
          array['carnets', 'door_tablet', 'guest_passes', 'payment_reminders', 'report_design', 'stock'],
          'it lists exactly the six additions');
select is((select a ->> 'needs' from jsonb_array_elements(public.setup_level_catalogue() -> 'additions') a
            where a ->> 'addition' = 'door_tablet'), 'simple', 'the door tablet needs bookings at simple');

create or replace function pg_temp.level_features(p_process text, p_level text) returns jsonb language sql as $$
  select l -> 'features'
    from jsonb_array_elements(public.setup_level_catalogue() -> 'processes') p,
         jsonb_array_elements(p -> 'levels') l
   where p ->> 'process' = p_process and l ->> 'level' = p_level
$$;
select ok(pg_temp.level_features('bookings', 'measured') ? 'kioskMode',
          'measured keeps the door tablet in its earlier meaning');
select ok(pg_temp.level_features('money', 'invoices') ? 'paymentReminders'
          and pg_temp.level_features('money', 'invoices') ? 'carnets',
          'invoices keeps the reminders and the carnets');
select ok(pg_temp.level_features('purchases', 'full') ? 'stockManagement', 'purchases full keeps the stock');
select is((select p -> 'additions' from jsonb_array_elements(public.setup_level_catalogue() -> 'presets') p
            where p ->> 'preset' = 'complet'),
          '["door_tablet", "payment_reminders", "carnets", "guest_passes", "report_design", "stock"]'::jsonb,
          'the complete preset names the additions its levels carried');

select * from finish();
rollback;
