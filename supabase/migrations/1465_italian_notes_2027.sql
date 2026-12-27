-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
--
-- From 1 January 2027 two notes on Italian documents name the law in force.
--   * The tax reference: the note of the flat-rate regime and the one of VAT that is due when it is paid get a second
--     version from that day, and the version before each is closed. The specification of the electronic invoice names
--     the articles; the rows wait for a confirmation.
--   * The day of a document decides its notes. A credit note says what its invoice said, so it freezes the day of that
--     invoice, in the time zone of the business, as notes_on. Any other invoice has no such key: its own day decides.
-- No invoice that is issued changes. An app of an earlier release reads what it read before.

-- ── 1. the tax reference ──
-- the version in force ends the day the next one begins
update public.tax_reference set valid_to = date '2027-01-01'
 where domain = 'exemption_text' and country = 'IT' and key in ('exempt', 'exigibility_receipts')
   and valid_to is null and valid_from < date '2027-01-01';

-- BEGIN GENERATED SEED (dart run tool/build_tax_reference_seed.dart)
insert into public.tax_reference
  (domain, country, key, valid_from, value, source, confirmed)
values
('exemption_text', 'IT', 'exempt', '2027-01-01', '{"regime":"exempt","text":"Operazione senza applicazione dell''IVA ai sensi degli artt. 232-243, D.Lgs. 117/2026."}'::jsonb, 'Specifiche tecniche del formato FatturaPA, version 1.5 of 20 November 2026, table RegimeFiscale, RF19: artt. 232-243 D.Lgs. 117/2026, https://www.fatturapa.gov.it/it/norme-e-regole/documentazione-fattura-elettronica/formato-fatturapa/; not confirmed by a professional', false),
('exemption_text', 'IT', 'exigibility_receipts', '2027-01-01', '{"regime":"exigibility_receipts","text":"IVA per cassa (art. 132 D.Lgs. 10/2026)."}'::jsonb, 'Specifiche tecniche del formato FatturaPA, version 1.5 of 20 November 2026, table RegimeFiscale, RF17: art. 132 D.Lgs. 10/2026, https://www.fatturapa.gov.it/it/norme-e-regole/documentazione-fattura-elettronica/formato-fatturapa/; not confirmed by a professional', false)
on conflict (domain, country, key, valid_from) do nothing;
-- END GENERATED SEED

-- ── 2. what a credit note freezes ──
-- The legal snapshot of [p_invoice] with what it takes from the invoice it credits: the rule for goods, or its absence,
-- because a credit note takes back tax that fell due by that rule, and notes_on, the day whose notes that invoice
-- printed. Any other invoice keeps its snapshot as it is.
create or replace function public.invoice_legal_snapshot_credited(p_invoice public.invoices)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_goods text;
  v_notes_on date;
  v_body jsonb;
begin
  if p_invoice.credit_of_invoice_id is null then return p_invoice.legal_snapshot; end if;
  select i.legal_snapshot ->> 'vat_exigibility_goods', public.business_day(i.workspace_id, i.issued_at)
    into v_goods, v_notes_on
    from public.invoices i where i.id = p_invoice.credit_of_invoice_id and i.workspace_id = p_invoice.workspace_id;
  v_body := (p_invoice.legal_snapshot - 'fingerprint' - 'vat_exigibility_goods')
    || jsonb_strip_nulls(jsonb_build_object('vat_exigibility_goods', v_goods, 'notes_on', v_notes_on));
  return v_body || jsonb_build_object('fingerprint',
    encode(extensions.digest(convert_to(v_body::text, 'UTF8'), 'sha256'), 'hex'));
end
$fn$;
revoke execute on function public.invoice_legal_snapshot_credited(public.invoices) from public, anon, authenticated;

select public.set_deskilo_schema_version(1465);
