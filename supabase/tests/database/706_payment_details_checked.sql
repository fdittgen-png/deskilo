-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4647 (1104): the bank details members are told to pay into are checked when they are written, by the rules of the
-- app (payment_details_check.dart): an IBAN by its country's length and check digits, a BIC by its shape, a Swiss
-- QR-IBAN by its bank number, a bank code by the country's scheme, a PayPal handle without spaces. Each refusal has
-- its own code. Only the fields a write changes are checked: a value stored before the check never blocks another
-- field's change nor any other change of the business.
begin;
select plan(30);

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('00000000-0000-4000-8000-0000004647d1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
        'owner@payment-details.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment) values
 ('00000000-0000-4000-8000-0000004647c1', 'Details FR', 'FR', 'EUR', 'Europe/Paris', '00000000-0000-4000-8000-0000004647d1', 'dev'),
 ('00000000-0000-4000-8000-0000004647c2', 'Details CH', 'CH', 'CHF', 'Europe/Zurich', '00000000-0000-4000-8000-0000004647d1', 'dev'),
 ('00000000-0000-4000-8000-0000004647c3', 'Details GB', 'GB', 'GBP', 'Europe/London', '00000000-0000-4000-8000-0000004647d1', 'dev'),
 ('00000000-0000-4000-8000-0000004647c4', 'Details US', 'US', 'USD', 'America/New_York', '00000000-0000-4000-8000-0000004647d1', 'dev');

create function pg_temp.set_details(p_ws text, p jsonb) returns void language sql as $$
  update public.workspaces set payment_instructions = coalesce(payment_instructions, '{}'::jsonb) || p
   where id = ('00000000-0000-4000-8000-0000004647' || p_ws)::uuid;
$$;

-- ── the rules, as the app's unit table holds them ───────────────────────
select is(public.payment_detail_problem('{"iban": "FR14 2004 1010 0505 0001 3M02 606"}', 'sepa'), null, 'a French IBAN');
select is(public.payment_detail_problem('{"iban": "de89370400440532013000"}', 'sepa'), null, 'a German IBAN, in any case, without spaces');
select is(public.payment_detail_problem('{"iban": "IT60 X054 2811 1010 0000 0123 456"}', 'sepa'), null, 'an Italian IBAN');
select is(public.payment_detail_problem('{"iban": "GB29 NWBK 6016 1331 9268 19"}', 'uk'), null, 'a British IBAN');
select is(public.payment_detail_problem('{"iban": "DE89 3704 0044 0532 0130 01"}', 'sepa'), 'iban_check_digits', 'a mistyped digit');
select is(public.payment_detail_problem('{"iban": "CH93 0076 2011 6238 5295"}', 'ch'), 'iban_shape', 'a character short for Switzerland');
select is(public.payment_detail_problem('{"iban": "1234 5678"}', 'sepa'), 'iban_shape', 'not an IBAN');
select is(public.payment_detail_problem('{"qr_iban": "CH44 3199 9123 0008 8901 2"}', 'ch'), null, 'a QR-IBAN');
select is(public.payment_detail_problem('{"qr_iban": "CH93 0076 2011 6238 5295 7"}', 'ch'), 'qr_iban_range', 'an ordinary Swiss IBAN as a QR-IBAN');
select is(public.payment_detail_problem('{"bic": "UBSW CH ZH 80A"}', 'ch'), null, 'a BIC printed in groups');
select is(public.payment_detail_problem('{"bic": "1234FRPP"}', 'sepa'), 'bic_shape', 'a BIC without the bank''s letters');
select is(public.payment_detail_problem('{"bank_code": "20-00-00"}', 'uk'), null, 'a sort code');
select is(public.payment_detail_problem('{"bank_code": "20-00-0"}', 'uk'), 'bank_code_shape', 'a sort code a digit short');
select is(public.payment_detail_problem('{"bank_code": "021000021"}', 'us'), null, 'a routing number');
select is(public.payment_detail_problem('{"bank_code": "021000022"}', 'us'), 'bank_code_shape', 'a routing number whose check digit is wrong');
select is(public.payment_detail_problem('{"bank_code": "12345-003"}', 'ca'), null, 'a transit and institution number');
select is(public.payment_detail_problem('{"bank_code": "30004"}', 'sepa'), null, 'an IBAN country''s bank code is part of its IBAN');
select is(public.payment_detail_problem('{"paypal_me": "atelier du marche"}', 'sepa'), 'paypal_space', 'a PayPal handle with spaces');
-- utc-date: any day the catalogue's Swiss entry is in force will do; no business is read here
select is(public.banking_scheme_of('CH', current_date), 'ch', 'the scheme is the country catalogue''s');

-- ── a write is refused by its code ──────────────────────────────────────
select throws_ok($$select pg_temp.set_details('c1', '{"iban": "DE89 3704 0044 0532 0130 01"}')$$, 'DKP04', null,
  'a mistyped IBAN is not written');
select throws_ok($$select pg_temp.set_details('c1', '{"iban": "FR14 2004"}')$$, 'DKP03', null, 'an IBAN too short is not written');
select throws_ok($$select pg_temp.set_details('c1', '{"bic": "AGRIFRP"}')$$, 'DKP05', null, 'a BIC of seven is not written');
select throws_ok($$select pg_temp.set_details('c2', '{"qr_iban": "CH93 0076 2011 6238 5295 7"}')$$, 'DKP06', null,
  'a Swiss business''s QR-IBAN outside the range is not written');
select throws_ok($$select pg_temp.set_details('c3', '{"bank_code": "20-00-0"}')$$, 'DKP07', null, 'a short sort code is not written');
select throws_ok($$select pg_temp.set_details('c4', '{"bank_code": "021000022"}')$$, 'DKP07', null, 'a wrong routing number is not written');
select throws_ok($$select pg_temp.set_details('c1', '{"paypal_me": "a b"}')$$, 'DKP08', null, 'a PayPal handle with a space is not written');
select lives_ok($$select pg_temp.set_details('c1', '{"iban": "FR14 2004 1010 0505 0001 3M02 606", "bic": "AGRIFRPP"}')$$,
  'right details are written');

-- ── a value stored before the check blocks nothing else ──────────────────
alter table public.workspaces disable trigger workspaces_payment_details_checked_update;
do $$ begin perform pg_temp.set_details('c3', '{"iban": "GB29 NWBK 6016 1331 9268 10"}'); end $$;
alter table public.workspaces enable trigger workspaces_payment_details_checked_update;
select lives_ok($$update public.workspaces set name = 'Details GB, renamed' where id = '00000000-0000-4000-8000-0000004647c3'$$,
  'a business whose stored IBAN fails the check is still renamed');
select lives_ok($$select pg_temp.set_details('c3', '{"paypal_me": "atelier"}')$$,
  'and another of its ways to pay still changes, the stored IBAN untouched');
select throws_ok($$select pg_temp.set_details('c3', '{"iban": "GB29 NWBK 6016 1331 9268 11"}')$$, 'DKP04', null,
  'while the IBAN itself, written again, is checked');

select * from finish();
rollback;
