-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
--
-- In France the VAT of goods sold falls due with their delivery, that of services when they are paid (#5458).
--   * The tax reference: a new version of the policy row of France says goods: delivery; the version before it is closed.
--     A country without the key has one rule for everything.
--   * An invoice freezes vat_exigibility_goods beside vat_exigibility where that row is in force and the tax waits for
--     the money. An invoice without it counts as before, and a credit note takes the key of the invoice it credits.
--   * The return dates the goods of such an invoice apart from the rest, and the books let the tax of each wait on its own.
-- No invoice that is issued and no return that is filed changes. An app of an earlier release reads what it read before.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old)
              then replace(p_def, p_old, p_new) end;
$fn$;

-- ── 1. the tax reference ──
do $patch$
declare
  v_def text := pg_get_functiondef('public.tax_reference_valid(text, jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $a$array['standard', 'invoice_option', 'cash_option', 'cash_backstop']$a$,
    $a$array['standard', 'invoice_option', 'cash_option', 'cash_backstop', 'goods']$a$);
  v_def := pg_temp.anchor_replace(v_def,
    $a$ = any (array['none', 'end_of_following_year', 'one_year_after_issue']), false);$a$,
    $a$ = any (array['none', 'end_of_following_year', 'one_year_after_issue'])
         and (not p_value ? 'goods' or p_value -> 'goods' = '"delivery"'::jsonb), false);$a$);
  if v_def is null then raise exception 'tax_reference_valid is not the text this file changes' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;

-- the version in force ends the day the next one begins
update public.tax_reference set valid_to = date '2026-12-26'
 where domain = 'tax_point' and country = 'FR' and key = 'policy' and valid_to is null and valid_from < date '2026-12-26';

-- BEGIN GENERATED SEED (dart run tool/build_tax_reference_seed.dart)
insert into public.tax_reference
  (domain, country, key, valid_from, value, source, confirmed)
values
('exemption_text', 'FR', 'exigibility_receipts_services', '1900-01-01', '{"regime":"exigibility_receipts_services","text":"TVA sur les prestations de services acquittée sur les encaissements."}'::jsonb, 'CGI art. 269, 2, c, https://bofip.impots.gouv.fr/bofip/283-PGP.html, § 30, for an invoice that also holds goods (CGI art. 269, 2, a); not confirmed by a professional', false),
('tax_point', 'FR', 'policy', '2026-12-26', '{"standard":"receipt","invoice_option":true,"cash_option":false,"cash_backstop":"none","goods":"delivery"}'::jsonb, 'Goods at delivery, a deposit when it is received: CGI art. 269, 2, a, https://bofip.impots.gouv.fr/doctrine/pgp/534-PGP, § 1, 40, 65. Services when paid, unless the seller chose invoices: CGI art. 269, 2, c, https://bofip.impots.gouv.fr/bofip/283-PGP.html, § 30. Not confirmed by a professional', false)
on conflict (domain, country, key, valid_from) do nothing;
-- END GENERATED SEED

select public.set_deskilo_schema_version(1408);
