-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
--
-- What the tax reference says of France, put right. Rows of the reference only; every source was read on 2 January 2027.
--
--   exemption_text / not_subject_association, new, from 15 January 2027
--     old: none, an association printed the row not_subject, "… (art. 256 B du CGI)."
--     new: "Exonération de TVA, art. 261, 7-1° du CGI"
--     source: CGI art. 261, 7, 1°, a and b; BOI-TVA-CHAMP-30-10-30-10, § 1 and 20
--   exemption_text / not_subject: not changed. Art. 256 B is for persons under public law (BOI-TVA-CHAMP-10-20-10-10).
--   group_example / standard
--     old: "Prestations, boissons alcoolisées, sodas (taxe soda en sus)"
--     new: "Prestations, boissons alcoolisées"
--     source: https://entreprendre.service-public.gouv.fr/vosdroits/F22399; BOI-TVA-LIQ-30-10-10
--   group_example / not_subject
--     old: "Association non assujettie (art. 293 B CGI)"
--     new: "Association à but non lucratif (art. 261, 7-1° du CGI)"
--     source: as the first row; art. 293 B is the small-business scheme
--   rate / standard, its name alone: the rate, its day and its confirmation stay
--     old: "Standard 20 %"
--     new: "Taux normal 20 %"
--     source: BOI-TVA-LIQ-20, which calls the rate of 20 % "taux normal"
--   retention / voucher and retention / invoice
--     old: 6 years from the end of the financial year
--     new: 10 years from the end of the financial year
--     source: Code de commerce L123-22; https://entreprendre.service-public.gouv.fr/vosdroits/F10029, which names the invoices
--     of customers and suppliers among the vouchers
--
-- Since 1 January 2027 the law of VAT stands in the Code des impositions sur les biens et services. An invoice may name the
-- articles of the CGI until 30 June 2028 (BOI-RES-TVA-000253, 3.1).
--
-- An issued invoice keeps its sentence: the app reads the sentence of the day of the invoice, and the new one begins on a day
-- after this file is meant to run. If it runs later, its first day moves with it, here and in tax_reference.json.
-- A business that wrote a text of its own keeps it: that text stands with the business and is not touched. Its own rates keep
-- their names. A row the operator of a server has changed keeps its value: each update names the value it replaces.
-- Only rows of France change. None of them is confirmed by an accountant, so none is marked as confirmed by this file. An app
-- of an earlier release goes on with the row not_subject.

-- ── 1. the stored rows change in place ──
-- A second version that nobody confirmed would leave a reader without a day on the first one. The seed below inserts with "on
-- conflict do nothing", so each stored row is changed by name.
update public.tax_reference
   set value = jsonb_set(value, '{text}', to_jsonb('Prestations, boissons alcoolisées'::text)),
       source = 'Drinks without alcohol in closed containers 5.5 %, for immediate consumption 10 %: https://entreprendre.service-public.gouv.fr/vosdroits/F22399 and BOI-TVA-LIQ-30-10-10, https://bofip.impots.gouv.fr/bofip/2033-PGP.html (sweetened drinks included); read on 2 January 2027; starting points for the owner, not tax advice; not confirmed by a professional'
 where domain = 'group_example' and country = 'FR' and key = 'standard' and valid_from = date '1900-01-01'
   and value ->> 'text' = 'Prestations, boissons alcoolisées, sodas (taxe soda en sus)';

update public.tax_reference
   set value = jsonb_set(value, '{text}', to_jsonb('Association à but non lucratif (art. 261, 7-1° du CGI)'::text)),
       source = 'CGI art. 261, 7, 1°, BOI-TVA-CHAMP-30-10-30-10, https://bofip.impots.gouv.fr/bofip/1010-PGP.html; art. 293 B is the small-business scheme; read on 2 January 2027; starting points for the owner, not tax advice; not confirmed by a professional'
 where domain = 'group_example' and country = 'FR' and key = 'not_subject' and valid_from = date '1900-01-01'
   and value ->> 'text' = 'Association non assujettie (art. 293 B CGI)';

update public.tax_reference
   set value = jsonb_set(value, '{label}', to_jsonb('Taux normal 20 %'::text))
 where domain = 'rate' and country = 'FR' and key = 'standard' and valid_from = date '1900-01-01'
   and value ->> 'label' = 'Standard 20 %';

update public.tax_reference
   set value = jsonb_set(value, '{years}', '10'::jsonb),
       source = 'Code de commerce L123-22: accounting documents and vouchers 10 years from the end of the financial year; invoices of customers and suppliers are vouchers, https://entreprendre.service-public.gouv.fr/vosdroits/F10029; the tax audit alone asks 6 years (Livre des procédures fiscales L102 B); read on 2 January 2027; not yet verified by a person with the authority to confirm it'
 where domain = 'retention' and country = 'FR' and key in ('voucher', 'invoice') and valid_from = date '1900-01-01'
   and value ->> 'years' = '6';

-- ── 2. the rows ──
-- BEGIN GENERATED SEED (dart run tool/build_tax_reference_seed.dart)
insert into public.tax_reference
  (domain, country, key, valid_from, value, source, confirmed)
values
('exemption_text', 'FR', 'not_subject_association', '2027-01-15', '{"regime":"not_subject_association","text":"Exonération de TVA, art. 261, 7-1° du CGI"}'::jsonb, 'CGI art. 261, 7, 1°, a and b (services to members and non-commercial activities of non-profit bodies), BOI-TVA-CHAMP-30-10-30-10, https://bofip.impots.gouv.fr/bofip/1010-PGP.html, § 1 and 20; an invoice without VAT names the provision, BOI-TVA-DECLA-30-20-20-10, § 490; invoices may name the CGI until 30 June 2028, BOI-RES-TVA-000253, 3.1; read on 2 January 2027; not confirmed by a professional', false),
('group_example', 'FR', 'not_subject', '1900-01-01', '{"group":"not_subject","text":"Association à but non lucratif (art. 261, 7-1° du CGI)","position":7}'::jsonb, 'CGI art. 261, 7, 1°, BOI-TVA-CHAMP-30-10-30-10, https://bofip.impots.gouv.fr/bofip/1010-PGP.html; art. 293 B is the small-business scheme; read on 2 January 2027; starting points for the owner, not tax advice; not confirmed by a professional', false),
('group_example', 'FR', 'standard', '1900-01-01', '{"group":"standard","text":"Prestations, boissons alcoolisées","position":0}'::jsonb, 'Drinks without alcohol in closed containers 5.5 %, for immediate consumption 10 %: https://entreprendre.service-public.gouv.fr/vosdroits/F22399 and BOI-TVA-LIQ-30-10-10, https://bofip.impots.gouv.fr/bofip/2033-PGP.html (sweetened drinks included); read on 2 January 2027; starting points for the owner, not tax advice; not confirmed by a professional', false),
('rate', 'FR', 'standard', '1900-01-01', '{"label":"Taux normal 20 %","percent":20.0,"group":"standard","category":"S","position":0}'::jsonb, 'vat_catalogue.dart (#534): verified 2026-08 against the Tax Foundation EU table, skatteetaten.no, estv.admin.ch and CRA', true),
('retention', 'FR', 'invoice', '1900-01-01', '{"years":10,"from":"fiscal_year_end"}'::jsonb, 'Code de commerce L123-22: accounting documents and vouchers 10 years from the end of the financial year; invoices of customers and suppliers are vouchers, https://entreprendre.service-public.gouv.fr/vosdroits/F10029; the tax audit alone asks 6 years (Livre des procédures fiscales L102 B); read on 2 January 2027; not yet verified by a person with the authority to confirm it', false),
('retention', 'FR', 'voucher', '1900-01-01', '{"years":10,"from":"fiscal_year_end"}'::jsonb, 'Code de commerce L123-22: accounting documents and vouchers 10 years from the end of the financial year; invoices of customers and suppliers are vouchers, https://entreprendre.service-public.gouv.fr/vosdroits/F10029; the tax audit alone asks 6 years (Livre des procédures fiscales L102 B); read on 2 January 2027; not yet verified by a person with the authority to confirm it', false)
on conflict (domain, country, key, valid_from) do nothing;
-- END GENERATED SEED

select public.set_deskilo_schema_version(1692);
