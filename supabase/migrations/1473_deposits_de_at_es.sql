-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (three countries that refused a deposit invoice make one; an app of the last release reads the same documents)
--
-- Deposit invoices in Germany, Austria and Spain.
--
--   * The VAT of a deposit invoice stands in the return on the day its money came in: nothing while it is unpaid, a part on
--     the day of that part. An invoice that is no deposit keeps its day.
--   * After a change of the VAT rate Germany takes the new rate for the whole sale. The sold lines stand whole at it, and the
--     deposit is taken off with its own amount and tax at the old rate, so the group of the old rate comes out below zero.
--   * Austria and Spain have no rule recorded for that: their final invoice is refused, as before.

-- ── 1. the rows ──
-- BEGIN GENERATED SEED (dart run tool/build_tax_reference_seed.dart)
insert into public.tax_reference
  (domain, country, key, valid_from, value, source, confirmed)
values
('issuing_gate', 'AT', 'quote_deposit', '1900-01-01', '{"supported":true,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'A deposit invoice before the supply, taken off in the final invoice with its tax: UStG 1994 par. 11 (1) no. 1 and 4 (RIS), read 28 Dec 2026', false),
('issuing_gate', 'AT', 'quote_deposit_vat_on_receipt', '1900-01-01', '{"supported":true,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'VAT on money received before the supply arises in the period in which it came in: UStG 1994 par. 19 (2) no. 1 a (RIS), read 28 Dec 2026', false),
('issuing_gate', 'DE', 'quote_deposit', '1900-01-01', '{"supported":true,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'A deposit invoice before the supply, taken off in the final invoice with its tax: UStG par. 14 (4) no. 6 and (5), https://www.gesetze-im-internet.de/ustg_1980/__14.html, read 28 Dec 2026', false),
('issuing_gate', 'DE', 'quote_deposit_new_rate_whole', '1900-01-01', '{"supported":true,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'After a change of the VAT rate the new rate applies to the whole sale, also to the part paid in advance, and the tax on the advance is corrected in the period of the supply: UStG par. 27 (1), https://www.gesetze-im-internet.de/ustg_1980/__27.html, read 28 Dec 2026', false),
('issuing_gate', 'DE', 'quote_deposit_vat_on_receipt', '1900-01-01', '{"supported":true,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'VAT on money received before the supply arises in the period in which it came in, goods and services: UStG par. 13 (1) no. 1 a sentence 4, https://www.gesetze-im-internet.de/ustg_1980/__13.html, read 28 Dec 2026', false),
('issuing_gate', 'ES', 'quote_deposit', '1900-01-01', '{"supported":true,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'An invoice for an advance, issued through the national channel (F1, or F2 without a tax number): RD 1619/2012 art. 2 (1), 6 (1) i, 7 (1) c and 11, https://www.boe.es/buscar/act.php?id=BOE-A-2012-14696, read 28 Dec 2026', false),
('issuing_gate', 'ES', 'quote_deposit_vat_on_receipt', '1900-01-01', '{"supported":true,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'VAT on an advance falls due when it is collected, for the amounts received: Ley 37/1992 art. 75.Dos, https://www.boe.es/buscar/act.php?id=BOE-A-1992-28740, read 28 Dec 2026', false),
('rate', 'AT', 'intermediate', '1900-01-01', '{"label":"Ermäßigt 13 %","percent":13,"group":"intermediate","category":"S","position":1}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'AT', 'reduced', '1900-01-01', '{"label":"Ermäßigt 10 %","percent":10,"group":"reduced","category":"S","position":2}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'AT', 'standard', '1900-01-01', '{"label":"Normalsatz 20 %","percent":20,"group":"standard","category":"S","position":0}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'BE', 'intermediate', '1900-01-01', '{"label":"Verlaagd 12 %","percent":12,"group":"intermediate","category":"S","position":1}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'BE', 'reduced', '1900-01-01', '{"label":"Verlaagd 6 %","percent":6,"group":"reduced","category":"S","position":2}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'BE', 'standard', '1900-01-01', '{"label":"Standaard 21 %","percent":21,"group":"standard","category":"S","position":0}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'BG', 'reduced', '1900-01-01', '{"label":"Намалена 9 %","percent":9,"group":"reduced","category":"S","position":1}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'BG', 'standard', '1900-01-01', '{"label":"Стандартна 20 %","percent":20,"group":"standard","category":"S","position":0}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'CA', 'standard-13', '1900-01-01', '{"label":"HST 13 % (ON)","percent":13,"group":"standard","category":"S","position":1}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'CA', 'standard-14', '1900-01-01', '{"label":"HST 14 % (NS)","percent":14,"group":"standard","category":"S","position":2}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'CA', 'standard-15', '1900-01-01', '{"label":"HST 15 % (NB/NL/PE)","percent":15,"group":"standard","category":"S","position":3}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'CA', 'standard-5', '1900-01-01', '{"label":"GST 5 % (AB/BC/MB/NT/NU/SK/YT)","percent":5,"group":"standard","category":"S","position":0}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'CH', 'exempt', '1900-01-01', '{"label":"Ausgenommen (Vermietung)","percent":0,"group":"exempt","category":"E","exemption_reason":"Von der Steuer ausgenommen (Art. 21 Abs. 2 Ziff. 21 MWSTG)","position":3}'::jsonb, 'vat_catalogue.dart (#2359, #2360): the statutory reason of the exempt line; typed in code, not re-verified', false),
('rate', 'CH', 'intermediate', '2028-01-01', '{"label":"Hébergement 4,0 %","percent":4,"group":"intermediate","category":"S","position":1}'::jsonb, 'Federal Council voting explanations and BSV/admin.ch for the popular vote of 2026-11-29 on the financing of the 13th AHV pension by VAT (bsv.admin.ch/de/abstimmung-13-ahv-rente, admin.ch news release gZ4zhuBYFjyi): normal rate 8.1 to 8.5 %, special accommodation rate 3.8 to 4.0 %, reduced rate 2.6 % unchanged, from 2028-01-01 if the people say yes; NOT in force and NOT confirmed until the vote passes and the ESTV publishes the date (confirm or withdraw the version then)', false),
('rate', 'CY', 'intermediate', '1900-01-01', '{"label":"Reduced 9 %","percent":9,"group":"intermediate","category":"S","position":1}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'CY', 'reduced', '1900-01-01', '{"label":"Reduced 5 %","percent":5,"group":"reduced","category":"S","position":2}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'CY', 'standard', '1900-01-01', '{"label":"Standard 19 %","percent":19,"group":"standard","category":"S","position":0}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'CZ', 'reduced', '1900-01-01', '{"label":"Snížená 12 %","percent":12,"group":"reduced","category":"S","position":1}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'CZ', 'standard', '1900-01-01', '{"label":"Základní 21 %","percent":21,"group":"standard","category":"S","position":0}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'DE', 'reduced', '1900-01-01', '{"label":"Ermäßigt 7 %","percent":7,"group":"reduced","category":"S","position":1}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'DE', 'standard', '1900-01-01', '{"label":"Regelsatz 19 %","percent":19,"group":"standard","category":"S","position":0}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'DK', 'standard', '1900-01-01', '{"label":"Standard 25 %","percent":25,"group":"standard","category":"S","position":0}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'EE', 'intermediate', '1900-01-01', '{"label":"Vähendatud 13 %","percent":13,"group":"intermediate","category":"S","position":1}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'EE', 'reduced', '1900-01-01', '{"label":"Vähendatud 9 %","percent":9,"group":"reduced","category":"S","position":2}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'EE', 'standard', '2025-07-01', '{"label":"Standardmäär 24 %","percent":24,"group":"standard","category":"S","position":0}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'ES', 'reduced', '1900-01-01', '{"label":"Reducido 10 %","percent":10,"group":"reduced","category":"S","position":1}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'ES', 'standard', '1900-01-01', '{"label":"General 21 %","percent":21,"group":"standard","category":"S","position":0}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'ES', 'super_reduced', '1900-01-01', '{"label":"Superreducido 4 %","percent":4,"group":"super_reduced","category":"S","position":2}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'FI', 'reduced', '1900-01-01', '{"label":"Alennettu 10 %","percent":10,"group":"reduced","category":"S","position":2}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'FR', 'intermediate', '1900-01-01', '{"label":"Intermédiaire 10 %","percent":10,"group":"intermediate","category":"S","position":1}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'FR', 'standard', '1900-01-01', '{"label":"Standard 20 %","percent":20,"group":"standard","category":"S","position":0}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'GB', 'exempt', '1900-01-01', '{"label":"Exempt (land)","percent":0,"group":"exempt","category":"E","exemption_reason":"VAT Act 1994, Schedule 9, Group 1 (land)","position":3}'::jsonb, 'vat_catalogue.dart (#2359, #2360): the statutory reason of the exempt line; typed in code, not re-verified', false),
('rate', 'GB', 'reduced', '1997-09-01', '{"label":"Reduced 5 %","percent":5,"group":"reduced","category":"S","position":1}'::jsonb, 'vat_catalogue.dart (#2359): VAT Act 1994; not re-verified since the catalogue was written', false),
('rate', 'GB', 'standard', '2011-01-04', '{"label":"Standard 20 %","percent":20,"group":"standard","category":"S","position":0}'::jsonb, 'vat_catalogue.dart (#2359): VAT Act 1994; not re-verified since the catalogue was written', false),
('rate', 'GB', 'zero', '1900-01-01', '{"label":"Zero 0 %","percent":0,"group":"zero","category":"Z","position":2}'::jsonb, 'vat_catalogue.dart (#2359): VAT Act 1994; not re-verified since the catalogue was written', false),
('rate', 'GR', 'intermediate', '1900-01-01', '{"label":"Μειωμένος 13 %","percent":13,"group":"intermediate","category":"S","position":1}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'GR', 'reduced', '1900-01-01', '{"label":"Μειωμένος 6 %","percent":6,"group":"reduced","category":"S","position":2}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'GR', 'standard', '1900-01-01', '{"label":"Κανονικός 24 %","percent":24,"group":"standard","category":"S","position":0}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'HR', 'intermediate', '1900-01-01', '{"label":"Snižena 13 %","percent":13,"group":"intermediate","category":"S","position":1}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'HR', 'reduced', '1900-01-01', '{"label":"Snižena 5 %","percent":5,"group":"reduced","category":"S","position":2}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'HR', 'standard', '1900-01-01', '{"label":"Standardna 25 %","percent":25,"group":"standard","category":"S","position":0}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'HU', 'intermediate', '1900-01-01', '{"label":"Kedvezményes 18 %","percent":18,"group":"intermediate","category":"S","position":1}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'HU', 'reduced', '1900-01-01', '{"label":"Kedvezményes 5 %","percent":5,"group":"reduced","category":"S","position":2}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'HU', 'standard', '1900-01-01', '{"label":"Általános 27 %","percent":27,"group":"standard","category":"S","position":0}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'IE', 'reduced', '1900-01-01', '{"label":"Reduced 9 %","percent":9,"group":"reduced","category":"S","position":2}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'IE', 'standard', '1900-01-01', '{"label":"Standard 23 %","percent":23,"group":"standard","category":"S","position":0}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'IT', 'intermediate', '1900-01-01', '{"label":"Ridotta 10 %","percent":10,"group":"intermediate","category":"S","position":1}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'IT', 'reduced', '1900-01-01', '{"label":"Ridotta 5 %","percent":5,"group":"reduced","category":"S","position":2}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'IT', 'standard', '1900-01-01', '{"label":"Ordinaria 22 %","percent":22,"group":"standard","category":"S","position":0}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'IT', 'super_reduced', '1900-01-01', '{"label":"Minima 4 %","percent":4,"group":"super_reduced","category":"S","position":3}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'LT', 'intermediate', '1900-01-01', '{"label":"Lengvatinis 9 %","percent":9,"group":"intermediate","category":"S","position":1}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'LT', 'reduced', '1900-01-01', '{"label":"Lengvatinis 5 %","percent":5,"group":"reduced","category":"S","position":2}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'LT', 'standard', '1900-01-01', '{"label":"Standartinis 21 %","percent":21,"group":"standard","category":"S","position":0}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'LU', 'intermediate', '1900-01-01', '{"label":"Intermédiaire 14 %","percent":14,"group":"intermediate","category":"S","position":1}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'LU', 'reduced', '1900-01-01', '{"label":"Réduit 8 %","percent":8,"group":"reduced","category":"S","position":2}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'LU', 'standard', '1900-01-01', '{"label":"Normal 17 %","percent":17,"group":"standard","category":"S","position":0}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'LU', 'super_reduced', '1900-01-01', '{"label":"Super-réduit 3 %","percent":3,"group":"super_reduced","category":"S","position":3}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'LV', 'intermediate', '1900-01-01', '{"label":"Samazinātā 12 %","percent":12,"group":"intermediate","category":"S","position":1}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'LV', 'reduced', '1900-01-01', '{"label":"Samazinātā 5 %","percent":5,"group":"reduced","category":"S","position":2}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'LV', 'standard', '1900-01-01', '{"label":"Standarta 21 %","percent":21,"group":"standard","category":"S","position":0}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'MT', 'intermediate', '1900-01-01', '{"label":"Reduced 7 %","percent":7,"group":"intermediate","category":"S","position":1}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'MT', 'reduced', '1900-01-01', '{"label":"Reduced 5 %","percent":5,"group":"reduced","category":"S","position":2}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'MT', 'standard', '1900-01-01', '{"label":"Standard 18 %","percent":18,"group":"standard","category":"S","position":0}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'NL', 'reduced', '1900-01-01', '{"label":"Laag 9 %","percent":9,"group":"reduced","category":"S","position":1}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'NL', 'standard', '1900-01-01', '{"label":"Hoog 21 %","percent":21,"group":"standard","category":"S","position":0}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'NO', 'intermediate', '1900-01-01', '{"label":"Næringsmidler 15 %","percent":15,"group":"intermediate","category":"S","position":1}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'NO', 'reduced', '1900-01-01', '{"label":"Redusert 12 %","percent":12,"group":"reduced","category":"S","position":2}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'NO', 'standard', '1900-01-01', '{"label":"Alminnelig 25 %","percent":25,"group":"standard","category":"S","position":0}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'PL', 'intermediate', '1900-01-01', '{"label":"Obniżona 8 %","percent":8,"group":"intermediate","category":"S","position":1}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'PL', 'reduced', '1900-01-01', '{"label":"Obniżona 5 %","percent":5,"group":"reduced","category":"S","position":2}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'PL', 'standard', '1900-01-01', '{"label":"Podstawowa 23 %","percent":23,"group":"standard","category":"S","position":0}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'PT', 'intermediate', '1900-01-01', '{"label":"Intermédia 13 %","percent":13,"group":"intermediate","category":"S","position":1}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'PT', 'reduced', '1900-01-01', '{"label":"Reduzida 6 %","percent":6,"group":"reduced","category":"S","position":2}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'PT', 'standard', '1900-01-01', '{"label":"Normal 23 %","percent":23,"group":"standard","category":"S","position":0}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'RO', 'reduced', '2025-08-01', '{"label":"Redusă 11 %","percent":11,"group":"reduced","category":"S","position":1}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'RO', 'standard', '2025-08-01', '{"label":"Standard 21 %","percent":21,"group":"standard","category":"S","position":0}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'SE', 'intermediate', '1900-01-01', '{"label":"Reducerad 12 %","percent":12,"group":"intermediate","category":"S","position":1}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'SE', 'reduced', '1900-01-01', '{"label":"Reducerad 6 %","percent":6,"group":"reduced","category":"S","position":2}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'SE', 'standard', '1900-01-01', '{"label":"Standard 25 %","percent":25,"group":"standard","category":"S","position":0}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'SI', 'reduced', '1900-01-01', '{"label":"Znižana 5 %","percent":5,"group":"reduced","category":"S","position":2}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'SI', 'standard', '1900-01-01', '{"label":"Splošna 22 %","percent":22,"group":"standard","category":"S","position":0}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'SK', 'intermediate', '2025-01-01', '{"label":"Znížená 19 %","percent":19,"group":"intermediate","category":"S","position":1}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'SK', 'reduced', '2025-01-01', '{"label":"Znížená 5 %","percent":5,"group":"reduced","category":"S","position":2}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('rate', 'SK', 'standard', '2025-01-01', '{"label":"Základná 23 %","percent":23,"group":"standard","category":"S","position":0}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true)
on conflict (domain, country, key, valid_from) do nothing;
-- END GENERATED SEED

-- Whether the VAT of a deposit invoice of a seller in [p_country] falls due with its money and not with the invoice. The row
-- has one meaning on every day, so an invoice of any date is read by it.
create function public.deposit_vat_on_receipt(p_country text)
returns boolean language sql stable security definer set search_path = public as $fn$
  select coalesce((select (t.value ->> 'supported')::boolean
                     from public.tax_reference t
                    where t.domain = 'issuing_gate' and t.key = 'quote_deposit_vat_on_receipt'
                      and t.country = upper(btrim(coalesce(p_country, '')))
                    order by t.valid_from desc limit 1), false)
$fn$;

-- Whether the VAT rate of the supply applies to the whole sale in the country of the business, also to what was paid in advance
-- at another rate. The opposite of deposit_rate_kept; a country has one of the two, or none and refuses.
create function public.deposit_new_rate_whole(p_workspace_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select coalesce((select (t.value ->> 'supported')::boolean
                     from public.workspaces w
                     join public.tax_reference t
                       on t.domain = 'issuing_gate' and t.key = 'quote_deposit_new_rate_whole'
                      and t.country = upper(btrim(coalesce(w.country_code, '')))
                      and t.valid_from <= public.workspace_today(w.id)
                      and (t.valid_to is null or t.valid_to > public.workspace_today(w.id))
                    where w.id = p_workspace_id
                    order by t.valid_from desc limit 1), false)
$fn$;

revoke execute on function public.deposit_vat_on_receipt(text) from public, anon, authenticated;
revoke execute on function public.deposit_new_rate_whole(uuid) from public, anon, authenticated;

-- ── 2. the functions that learn it ──
-- replaces `p_old` where it stands exactly once, else null
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;
-- Restates the function [p_function] with [p_old] replaced by [p_new]; an anchor that is not there exactly once stops the file.
create or replace function pg_temp.patch(p_function text, p_old text, p_new text) returns void language plpgsql as $fn$
declare
  v text := pg_temp.anchor_replace(pg_get_functiondef(p_function::regprocedure), p_old, p_new);
begin
  if v is null then raise exception '%: its anchor is not there exactly once', p_function using errcode = 'DK409'; end if;
  execute v;
end
$fn$;

select pg_temp.patch('public.vat_return_parts(uuid,date,date)', $a$    -- paymentsOf: the instalments recorded one by one, capped at the$a$,
  $a$    -- a deposit that was asked is dated by its money alone, its credit note by the refund: a cash rule's last day is counted
    -- from a supply, and there was none yet
    if exists (select 1 from jsonb_array_elements(inv.lines) l where l #>> '{commercial,deposit,role}' = 'asked')
       and public.deposit_vat_on_receipt(coalesce(nullif(inv.legal_snapshot ->> 'seller_country', ''), v_country)) then
      v_rule := 'receipt';
      v_backstop := 'none';
    end if;

    -- paymentsOf: the instalments recorded one by one, capped at the$a$);

-- where the new rate applies to the whole sale there is no pair of lines: the answer names the lines of the deposits whose
-- rate changed, once deposit_shares found that none is higher than what it was paid for
select pg_temp.patch('public.deposit_rate_pairs(public.standalone_invoice_drafts,jsonb,jsonb,text)', $a$or not public.deposit_rate_kept(v_ws.id) then
    return '[]'::jsonb;$a$, $a$or not public.deposit_rate_kept(v_ws.id) then
    if public.deposit_new_rate_whole(v_ws.id) and exists (select 1 from jsonb_array_elements(v_shares) s where (s ->> 'changed')::boolean) then
      if exists (select 1 from jsonb_array_elements(v_shares) s where (s ->> 'rest')::bigint > 0) then return null; end if;
      return jsonb_build_object('corrected', (select jsonb_agg(v_deposits -> ((s ->> 'o')::int - 1) #> '{l,commercial,line_id}')
                                                from jsonb_array_elements(v_shares) s where (s ->> 'changed')::boolean));
    end if;
    return '[]'::jsonb;$a$);
select pg_temp.patch('public.standalone_invoice_deposit_lines(public.standalone_invoice_drafts,jsonb,text)', $a$  v_pairs jsonb;
$a$, $a$  v_pairs jsonb;
  v_corrected jsonb := '[]'::jsonb; -- the lines that take off a deposit of another rate where the new one applies to the whole sale
$a$);
select pg_temp.patch('public.standalone_invoice_deposit_lines(public.standalone_invoice_drafts,jsonb,text)', $a$    v_lines := v_pairs || v_lines;$a$,
  $a$    if jsonb_typeof(v_pairs) = 'object' then
      v_corrected := v_pairs -> 'corrected';
      -- the sale became cheaper than what was paid for it: that is money to give back, not an invoice
      if (select sum((l #>> '{commercial,amounts,gross_minor}')::bigint) from jsonb_array_elements(p_lines || v_lines) l) < 0 then
        return '{"lines": [], "missing": ["deposit_exceeds"]}'::jsonb;
      end if;
    else
      v_lines := v_pairs || v_lines;
    end if;$a$);
select pg_temp.patch('public.standalone_invoice_deposit_lines(public.standalone_invoice_drafts,jsonb,text)', $a$from jsonb_array_elements(p_lines || v_lines) l
        group by$a$, $a$from jsonb_array_elements(p_lines || v_lines) l
        -- the group of an old rate comes out below zero there, by exactly the deposit it takes off
        where not v_corrected @> jsonb_build_array(coalesce(l #> '{commercial,line_id}', 'null'::jsonb))
        group by$a$);

-- ── 3. the day of the money ──
-- A payment of such a deposit invoice counts on the day the money came in, however it was assigned: the return, the books and
-- the app date the tax by `matched_at`. Where the books of that day are closed it stays in the open period.
create function public.deposit_payment_day()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_at timestamptz;
begin
  select (le.occurred_on + time '12:00') at time zone coalesce(nullif(w.timezone, ''), 'UTC') into v_at
    from public.invoices i
    join public.workspaces w on w.id = i.workspace_id
    join public.ledger_entries le on le.id = new.payment_ledger_id
   where i.id = new.invoice_id and le.occurred_on < public.workspace_today(w.id)
     and public.deposit_vat_on_receipt(coalesce(nullif(i.legal_snapshot ->> 'seller_country', ''), w.country_code))
     and exists (select 1 from jsonb_array_elements(i.lines) l where l #>> '{commercial,deposit,role}' = 'asked')
     and not public.book_period_closed(w.id, le.occurred_on);
  new.matched_at := coalesce(v_at, new.matched_at);
  return new;
end
$fn$;
revoke execute on function public.deposit_payment_day() from public, anon, authenticated;
create trigger invoice_match_payments_deposit_day before insert on public.invoice_match_payments
  for each row execute function public.deposit_payment_day();

select public.set_deskilo_schema_version(1473);
