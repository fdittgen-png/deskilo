-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (rows of a reference table for a country that had none; an app of the last release reads them as those of every other country)
--
-- A till for British businesses. The United Kingdom asks nobody for a certified till, so a business that declares that no
-- fiscal register obligation applies to it sells, corrects, reconciles its tenders and takes a payment of an invoice, as in
-- Spain. Its receipt is the simplified invoice of the VAT Regulations. Nothing is declared for a business: until it says so
-- itself, the cautious case holds and the till refuses, as in every country.
insert into public.counter_country_operations
  (country_code, operation, regime, specification, specification_version, effective_from, adapter, evidence, outcome, reason, confirmed)
values
  ('GB', 'issue_receipt', 'none', 'The Value Added Tax Regulations 1995, regulation 16A (simplified invoices)', 'SI 2012/2951', date '2013-01-01', 'counter_receipt_v1', 'pgTAP 520 (finalize, number once, frozen original) and 521 (totals in 0, 2 and 3 decimals); for a supply above 250 pounds the buyer gets a full invoice', 'supported', '', false),
  ('GB', 'correct_receipt', 'none', 'The Value Added Tax Regulations 1995, regulation 16A (simplified invoices)', 'SI 2012/2951', date '2013-01-01', 'counter_receipt_v1', 'pgTAP 522 (a correction is a new receipt citing the original)', 'supported', '', false),
  ('GB', 'reconcile_tender', 'none', 'The Value Added Tax Regulations 1995, regulation 16A (simplified invoices)', 'SI 2012/2951', date '2013-01-01', 'counter_receipt_v1', 'pgTAP 523 (tender states and reconciliation)', 'supported', '', false),
  ('GB', 'settle_invoice', 'none', 'The Value Added Tax Regulations 1995, regulation 16A (simplified invoices)', 'SI 2012/2951', date '2013-01-01', 'counter_receipt_v1', 'pgTAP 761 (a payment at the till settles an invoice and adds no revenue)', 'supported', '', false),
  ('GB', 'issue_receipt', 'register_required', 'The Value Added Tax Regulations 1995 (no British rule asks for a certified till; the case is one the business declares)', 'SI 1995/2518', date '2013-01-01', null, 'none: no adapter signs, certifies or exports a fiscal record', 'unavailable', 'A fiscal register obligation applies in this case and no fiscal adapter exists: nothing is numbered and no tender is taken.', false),
  ('GB', 'correct_receipt', 'register_required', 'The Value Added Tax Regulations 1995 (no British rule asks for a certified till; the case is one the business declares)', 'SI 1995/2518', date '2013-01-01', null, 'none: no adapter signs, certifies or exports a fiscal record', 'unavailable', 'A fiscal register obligation applies in this case and no fiscal adapter exists: nothing is numbered and no tender is taken.', false),
  ('GB', 'reconcile_tender', 'register_required', 'The Value Added Tax Regulations 1995 (no British rule asks for a certified till; the case is one the business declares)', 'SI 1995/2518', date '2013-01-01', null, 'none: no adapter signs, certifies or exports a fiscal record', 'unavailable', 'A fiscal register obligation applies in this case and no fiscal adapter exists: nothing is numbered and no tender is taken.', false),
  ('GB', 'settle_invoice', 'register_required', 'The Value Added Tax Regulations 1995 (no British rule asks for a certified till; the case is one the business declares)', 'SI 1995/2518', date '2013-01-01', null, 'none: no adapter signs, certifies or exports a fiscal record', 'unavailable', 'A fiscal register obligation applies in this case and no fiscal adapter exists: nothing is numbered and no tender is taken.', false),
  ('GB', 'sign_fiscal', 'register_required', 'The Value Added Tax Regulations 1995 (no British rule asks for a certified till; the case is one the business declares)', 'SI 1995/2518', date '2013-01-01', null, 'none: no adapter signs, certifies or exports a fiscal record', 'unavailable', 'A fiscal register obligation applies in this case and no fiscal adapter exists: nothing is numbered and no tender is taken.', false),
  ('GB', 'export_fiscal', 'register_required', 'The Value Added Tax Regulations 1995 (no British rule asks for a certified till; the case is one the business declares)', 'SI 1995/2518', date '2013-01-01', null, 'none: no adapter signs, certifies or exports a fiscal record', 'unavailable', 'A fiscal register obligation applies in this case and no fiscal adapter exists: nothing is numbered and no tender is taken.', false)
on conflict (country_code, operation, regime) do nothing;

select public.set_deskilo_schema_version(1483);
