-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- #5209 (9998) -- the creditor reference (ISO 11649, `RF`) is frozen at issue beside the QR reference.
--
-- `scor_reference_of` gives the vectors the Dart test pins for `scorReferenceOf`
-- (test/features/money/swiss_qr_bill_test.dart, "shared vectors with the database"). An invoice inserted after the
-- migration carries `legal_snapshot.rf` = that reference of its number, covered by the fingerprint; a credit note, a
-- number whose letters and digits pass 21 and an invoice issued before the trigger wrote it carry none; a caller never
-- chooses it.
begin;
select plan(11);

create or replace function pg_temp.seed() returns void language plpgsql as $seed$
declare
  u uuid := '00000000-0000-4000-8000-000005209a01';
  ws uuid; m uuid; inv uuid; credit uuid; long_n uuid; chosen uuid; legacy uuid;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password,
                          email_confirmed_at, created_at, updated_at)
  values (u, '00000000-0000-0000-0000-000000000000', 'authenticated',
          'authenticated', 'rf@deskilo.test', '', now(), now(), now());
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by)
  values ('RF', 'FR', 'EUR', 'Europe/Paris', u) returning id into ws;
  insert into public.members (workspace_id, user_id, is_owner, is_admin)
  values (ws, u, true, true) returning id into m;
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents,
                               currency, member_name, workspace_name, issuer_name, signature, legal_snapshot)
  values (ws, m, m, 'INV-2026-0007', 'Seven', '[]'::jsonb, 12000, 'EUR', 'Member', 'RF', 'Member', 'sig',
          '{"fingerprint": "x"}'::jsonb) returning id into inv;
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents,
                               currency, member_name, workspace_name, issuer_name, signature)
  values (ws, m, m, 'AV-2026-0001', 'Credit', '[]'::jsonb, -12000, 'EUR', 'Member', 'RF', 'Member', 'sig')
  returning id into credit;
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents,
                               currency, member_name, workspace_name, issuer_name, signature)
  values (ws, m, m, 'ABCDEFGHIJKLMNOPQ-2026-0001', 'Long', '[]'::jsonb, 5000, 'EUR', 'Member', 'RF', 'Member', 'sig')
  returning id into long_n;
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents,
                               currency, member_name, workspace_name, issuer_name, signature, legal_snapshot)
  values (ws, m, m, 'INV-2026-0008', 'Chosen', '[]'::jsonb, 5000, 'EUR', 'Member', 'RF', 'Member', 'sig',
          '{"rf": "RF18539007547034"}'::jsonb) returning id into chosen;
  -- An invoice issued before the migration: the trigger did not exist yet.
  alter table public.invoices disable trigger invoice_qrr_freeze;
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents,
                               currency, member_name, workspace_name, issuer_name, signature)
  values (ws, m, m, 'INV-2025-0001', 'Old', '[]'::jsonb, 3000, 'EUR', 'Member', 'RF', 'Member', 'sig')
  returning id into legacy;
  alter table public.invoices enable trigger invoice_qrr_freeze;
  perform set_config('deskilo.test.inv', inv::text, false);
  perform set_config('deskilo.test.credit', credit::text, false);
  perform set_config('deskilo.test.long', long_n::text, false);
  perform set_config('deskilo.test.chosen', chosen::text, false);
  perform set_config('deskilo.test.legacy', legacy::text, false);
end;
$seed$;
do $$ begin perform pg_temp.seed(); end $$;

create or replace function pg_temp.snap(p text) returns jsonb language sql as $$
  select legal_snapshot from public.invoices where id = current_setting('deskilo.test.' || p)::uuid
$$;

-- The vectors shared with the Dart test.
select is(public.scor_reference_of('INV-2026-0007'), 'RF48INV20260007', 'shared vector INV-2026-0007');
select is(public.scor_reference_of('539007547034'), 'RF18539007547034', 'shared vector of ISO 11649''s example');
select is(public.scor_reference_of('F-2026-0402'), 'RF49F20260402', 'shared vector F-2026-0402');
select is(public.scor_reference_of('ABCDEFGHIJKLMNOPQRSTU'), 'RF95ABCDEFGHIJKLMNOPQRSTU',
  'shared vector of 21 letters, the longest body');
select ok(public.scor_reference_of('ABCDEFGHIJKLMNOPQRSTUV') is null and public.scor_reference_of('--') is null,
  'more than 21 letters and digits, or none, give no reference');

select is(pg_temp.snap('inv') ->> 'rf', 'RF48INV20260007',
  'an invoice of 120.00 numbered INV-2026-0007 carries its creditor reference');
select is(pg_temp.snap('inv') ->> 'fingerprint',
  encode(extensions.digest(convert_to((pg_temp.snap('inv') - 'fingerprint')::text, 'UTF8'), 'sha256'), 'hex'),
  'the fingerprint covers the snapshot with its creditor reference');
select ok(pg_temp.snap('credit') is null or not pg_temp.snap('credit') ? 'rf', 'a credit note carries none');
select ok(not pg_temp.snap('long') ? 'rf' and pg_temp.snap('long') ? 'qrr',
  'a number whose letters and digits pass 21 carries none (its QR reference stays)');
select is(pg_temp.snap('chosen') ->> 'rf', 'RF21INV20260008',
  'the caller never chooses the reference: the number''s own is written');
select ok(pg_temp.snap('legacy') is null or not pg_temp.snap('legacy') ? 'rf',
  'an invoice issued before the migration keeps none (the app derives it)');

select * from finish();
rollback;
