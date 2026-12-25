-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The setup level catalogue lists seventeen additions beside the levels and says it is catalogue version 3: a level lists
-- its own features only, each feature stands in one level or one addition, and a preset names its additions.
-- Rolled back.
begin;
select plan(10);

select is(public.setup_level_catalogue() ->> 'catalogue_version', '3', 'the catalogue is version 3, its levels with their own features only');
select is((select array_agg(a ->> 'addition' order by a ->> 'addition')
             from jsonb_array_elements(public.setup_level_catalogue() -> 'additions') a),
          array['carnets', 'client_records', 'door_tablet', 'guest_passes', 'member_invoices', 'orders', 'payment_reminders',
                'premises', 'projects', 'quotes', 'report_design', 'sessions', 'sites', 'staff', 'stock', 'teachers', 'till'],
          'it lists exactly the seventeen additions');
select is((select a ->> 'needs' from jsonb_array_elements(public.setup_level_catalogue() -> 'additions') a
            where a ->> 'addition' = 'door_tablet'), 'simple', 'the door tablet needs bookings at simple');

create or replace function pg_temp.level_features(p_process text, p_level text) returns jsonb language sql as $$
  select l -> 'features'
    from jsonb_array_elements(public.setup_level_catalogue() -> 'processes') p,
         jsonb_array_elements(p -> 'levels') l
   where p ->> 'process' = p_process and l ->> 'level' = p_level
$$;
select ok(not pg_temp.level_features('bookings', 'measured') ? 'kioskMode', 'measured brings no door tablet');
select ok(pg_temp.level_features('money', 'invoices') ? 'standaloneInvoicing'
          and not pg_temp.level_features('money', 'invoices')
                  ?| array['paymentReminders', 'carnets', 'sessions', 'customerQuotes', 'salesOrders', 'subscriptionInvoices'],
          'invoices bring invoices: no reminders, carnets, classes, quotes, orders or memberships');
select ok(not pg_temp.level_features('purchases', 'full')
              ?| array['stockManagement', 'counterReceipts', 'premisesLease', 'assetRegister']
          and not pg_temp.level_features('purchases', 'expenses') ? 'expenseRepartition',
          'purchases bring no stock, no till, no lease and no cost shared among members');
select ok(pg_temp.level_features('community', 'organised') ? 'validationChain'
          and not pg_temp.level_features('community', 'organised') ?| array['clientRecords', 'employees', 'memberAbsences'],
          'an organised community brings approvals in steps: no client records and no staff');
select is((select count(*) from (
             select f from jsonb_array_elements(public.setup_level_catalogue() -> 'processes') p,
                           jsonb_array_elements(p -> 'levels') l, jsonb_array_elements_text(l -> 'features') f
             union all
             select f from jsonb_array_elements(public.setup_level_catalogue() -> 'additions') a,
                           jsonb_array_elements_text(a -> 'features') f) x
            group by f having count(*) > 1 limit 1), null, 'no feature stands in two places');
select is((select p -> 'additions' from jsonb_array_elements(public.setup_level_catalogue() -> 'presets') p
            where p ->> 'preset' = 'complet'),
          '["door_tablet", "payment_reminders", "carnets", "guest_passes", "report_design", "stock", "member_invoices", "sites",
            "client_records", "staff"]'::jsonb,
          'the complete preset names its additions');
select is((select p -> 'additions' from jsonb_array_elements(public.setup_level_catalogue() -> 'presets') p
            where p ->> 'preset' = 'essentiel'), '[]'::jsonb, 'the essential preset names none');

select * from finish();
rollback;
