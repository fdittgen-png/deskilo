-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
--
-- #5174 -- Bulgaria's currency is the euro since 1 January 2026 (BGN is withdrawn on that day in
-- currency_reference, 0993). The catalogue row a new Bulgarian workspace is created from carried BGN; it
-- carries EUR in place, as Croatia's row does: one row from 1900-01-01, no dated second row (an
-- unconfirmed successor would leave resolved(null) on the predecessor). An existing workspace keeps the
-- currency it stores: nothing is converted. An app of the last release reads the row as before and
-- proposes EUR to a new Bulgarian workspace.

-- ── 1. the stored row changes in place ───────────────────────────────────
-- The seed below inserts with "on conflict do nothing", so the row 0634 seeded is updated by name, one row.
do $bg$
declare
  v_rows int;
begin
  update public.tax_reference
     set value = jsonb_set(value, '{currency}', '"EUR"')
   where domain = 'country' and key = 'catalogue' and country = 'BG' and valid_from = date '1900-01-01'
     and value->>'currency' = 'BGN';
  get diagnostics v_rows = row_count;
  if v_rows > 1 then raise exception '1209: % BG catalogue rows in BGN', v_rows using errcode = 'P0001'; end if;
end;
$bg$;

-- ── 2. the rows ──────────────────────────────────────────────────────────
-- BEGIN GENERATED SEED (dart run tool/build_tax_reference_seed.dart)
insert into public.tax_reference
  (domain, country, key, valid_from, value, source, confirmed)
values
('country', 'BG', 'catalogue', '1900-01-01', '{"currency":"EUR","time_zone":"Europe/Sofia","banking_scheme":"sepa","position":21}'::jsonb, 'the catalogue a workspace is created from (#711): ISO 3166-1 country, ISO 4217 currency, IANA zone of the capital, banking scheme of the payment instructions. Creation defaults only: not a tax or issuing fact (issuing_gate carries those).', false)
on conflict (domain, country, key, valid_from) do nothing;
-- END GENERATED SEED

select public.set_deskilo_schema_version(1209);
