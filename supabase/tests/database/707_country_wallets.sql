-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4648 (1105): a country row names the phone wallets its payers use, and only wallets the payment instructions have a
-- field for; the countries where Wero or Lydia are in use name them, every other names none.
begin;
select plan(8);

select ok(public.tax_reference_valid('country',
  '{"currency": "EUR", "time_zone": "Europe/Paris", "banking_scheme": "sepa", "wallets": ["lydia", "wero"]}'),
  'a country may name the wallets its payers use');
select ok(public.tax_reference_valid('country',
  '{"currency": "EUR", "time_zone": "Europe/Paris", "banking_scheme": "sepa"}'),
  'a country without wallets is a country as before');
select ok(not public.tax_reference_valid('country',
  '{"currency": "EUR", "time_zone": "Europe/Paris", "banking_scheme": "sepa", "wallets": ["twint"]}'),
  'a wallet the payment instructions have no field for is refused');
select ok(not public.tax_reference_valid('country',
  '{"currency": "EUR", "time_zone": "Europe/Paris", "banking_scheme": "sepa", "wallets": "wero"}'),
  'wallets are a list');

select is((select value -> 'wallets' from public.tax_reference
            where domain = 'country' and key = 'catalogue' and country = 'FR' and valid_to is null),
  '["lydia", "wero"]'::jsonb, 'France names Lydia and Wero');
select is((select value -> 'wallets' from public.tax_reference
            where domain = 'country' and key = 'catalogue' and country = 'DE' and valid_to is null),
  '["wero"]'::jsonb, 'Germany names Wero');
select is((select value -> 'wallets' from public.tax_reference
            where domain = 'country' and key = 'catalogue' and country = 'GB' and valid_to is null),
  null, 'the United Kingdom names none');
select is((select value ->> 'banking_scheme' from public.tax_reference
            where domain = 'country' and key = 'catalogue' and country = 'FR' and valid_to is null),
  'sepa', 'the rest of a row is as it was');

select * from finish();
rollback;
