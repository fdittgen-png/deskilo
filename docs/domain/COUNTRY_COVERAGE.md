# Country coverage by operation

What each country of the operating catalogue can do in this build, per operation (#5116). The table is generated
from the sources the application already reads; nothing in it is typed by hand and nothing here is a new registry:

- the catalogue: `lib/core/country/country_seed.g.dart` (the `country` rows of the tax reference);
- the installed national modules: the installed lists of `lib/core/jurisdiction/` and
  `lib/features/money/application/jurisdiction/` (a country is installed when one of them carries its module);
- the national e-invoice connectors: `EInvoiceProvider` (`lib/features/money/domain/einvoice_providers.dart`);
- the dated rules: `assets/instance/tax_reference.json`, the versions in force (no successor closed them);
- the evidence: `docs/product/capabilities.json` through `tool/capability_evidence.dart`;
- the counter registry: `counter_country_operations` as the migrations write it (the till reads it through
  `counter_readiness_v1`);
- banking: the catalogue's banking scheme (`Country.scheme`) and the installed bank statement rules
  (`installed_bank_statements.dart`);
- the document format: the installed invoice mentions (`installed_invoice_mentions.dart`) and postal layouts;
- the accounting export: the installed formats by the chart they post to (`installed_accounting_formats.dart`);
- the archive: the installed archive contributions (`installed_archives.dart`);
- the public holidays: the server's `public_holidays(country, year)` rules as the last migration defining it writes
  them, and the open-data source's measured coverage (`holidaySourceCoverage`, `holiday_import.dart`);
- the payment means: the installed payment slips (`installed_payment_slips.dart`) and the catalogue's wallets
  (`Country.wallets`).

The derivation is `countryCoverage` (`lib/features/money/domain/country_coverage.dart`), the same one the screens call.

## The words

| status | meaning |
|---|---|
| not applicable | the rule does not apply: the reference says the country taxes sales, not value added |
| unknown | nothing says whether the obligation exists; never read as optional |
| unavailable | the obligation is known (VAT rates, an e-invoicing mandate, a registry row) and nothing installed carries it |
| needs setup | installed, not configured in this installation (shown in the application only, never here) |
| test only | installed and tested in the repository; no acceptance by an authority or platform is recorded |
| qualified | a per-country record confirms it (a counter registry row a tax professional confirmed) |
| stale | a recorded proof exists, but its component changed since |
| catalogue only | the country is in the catalogue and no module of it is installed |

A capability-wide record of `capabilities.json` names no country: it never makes a country qualified, and a sandbox
success never proves production.

"Catalogue only" applies to the operations a national module carries: VAT filing, e-invoicing, the counter, the
document format, the accounting export and the archive. Banking, the public holidays and the payment means are read
from the catalogue's own data or from a source that serves every country, so a catalogue country without a module
still shows what they read. An accounting export is "not applicable" where the installed archive keeps the readable
handover, which its contract reserves for a country that prescribes no national audit file; a postal layout alone
leaves the document format unknown, because an address says nothing about what an invoice must state.

## Country-scoped evidence records

A dated record of `docs/product/capabilities.json` (scope `provider_sandbox` or above) may name one country's operation
with five more keys, all or none: `country` (a catalogue code), `operation` (a column above, by its name in
`CoverageOperation`: `vatFiling`, `einvoiceTransmission`, `banking`, ...), `environment` (`sandbox` or `production`),
`release` (the application version it ran on) and `channel` (the release channel it was installed from).
`dart run tool/capability_evidence.dart` refuses a partial scope, an unknown country or operation, a counter operation
(the counter registry qualifies those), and a production record below `named_runtime`.

The record decides that country's cell, ahead of the capability-wide standing: a passing production record whose
component has not moved since makes it qualified, and the cell names its release and channel; a production record
whose component moved on makes it stale; a sandbox record, or one that did not pass, leaves it test only. No such
record exists yet, so no cell of the further operations is qualified.
 The detail in brackets is the fact the cell rests on: the module and format version of
the VAT writer, the format and connector of the e-invoice, the first day of an e-invoicing mandate, the banking scheme,
the installed module and format version of the other operations, the holiday source and its regional coverage, the
payment slip and wallets. The last column says whether the country's own reference rows are confirmed against their
source (`tax_reference.confirmed`): all, partly, none, or no rows.

No private installation detail appears here: whether a connector is configured, or a till commissioned, is the
installation's own and is shown only inside the application.

<!-- BEGIN GENERATED COVERAGE (dart run tool/build_country_coverage.dart) -->
| country | VAT filing | e-invoice generation | e-invoice transmission | counter, no register obligation | counter, register required | banking | document format | accounting export | archive | public holidays | payment means | reference confirmed |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| AT | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | test only (`sepa`) | catalogue only | catalogue only | catalogue only | test only (`Nager.Date, regional`) | unknown | partly |
| BE | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | test only (`sepa`) | catalogue only | catalogue only | catalogue only | test only (`Nager.Date, national only`) | test only (`wero`) | partly |
| CY | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | test only (`sepa`) | catalogue only | catalogue only | catalogue only | test only (`Nager.Date, national only`) | unknown | partly |
| DE | test only (`de.vat_filing elster-ustva-v11`) | test only (`en16931Ubl`) | test only (`peppol, mandate from 2025-01-01`) | test only | test only | test only (`sepa`) | test only (`de.invoice_mentions clauses-no-mention`) | test only (`de.datev_format extf-700`) | test only (`de.archive ao-146`) | test only (`public_holidays, Nager.Date, regional`) | test only (`wero`) | partly |
| EE | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | test only (`sepa`) | catalogue only | catalogue only | catalogue only | test only (`Nager.Date, national only`) | unknown | partly |
| ES | test only (`es.vat_filing aeat-303-2026`) | test only (`facturX`) | test only (`es_verifactu`) | test only | unavailable | test only (`sepa`) | test only (`es.invoice_mentions rd-1619-2012-art-15`) | unknown | unknown | test only (`Nager.Date, regional`) | unknown | partly |
| FI | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | test only (`sepa`) | catalogue only | catalogue only | catalogue only | test only (`Nager.Date, national only`) | unknown | partly |
| FR | test only (`fr.vat_filing edi-tva-ca3-infent`) | test only (`en16931Cii`) | test only (`fr_pa`) | test only | test only | test only (`sepa, statement rules`) | test only (`fr.invoice_mentions cgi-242-nonies-a`) | test only (`fr.fec_format a47-a-1-lpf`) | test only (`fr.archive art-l102-b-lpf`) | test only (`public_holidays, Nager.Date, national only`) | test only (`lydia, wero`) | partly |
| GR | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | test only (`sepa`) | catalogue only | catalogue only | catalogue only | test only (`Nager.Date, national only`) | unknown | partly |
| HR | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | test only (`sepa`) | catalogue only | catalogue only | catalogue only | test only (`Nager.Date, national only`) | unknown | partly |
| IE | unavailable | test only (`en16931Ubl`) | unknown | unknown | unknown | test only (`sepa`) | unknown (`postal layout only`) | not applicable (`readable-handover`) | test only (`ie.archive readable-handover`) | test only (`Nager.Date, national only`) | unknown | partly |
| IT | test only (`it.vat_filing lipe-ivp18`) | test only (`fatturaPa`) | test only (`it_sdi`) | unavailable | unavailable | test only (`sepa`) | test only (`it.invoice_mentions dpr-642-1972`) | unknown | unknown | test only (`Nager.Date, regional`) | unknown | partly |
| LT | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | test only (`sepa`) | catalogue only | catalogue only | catalogue only | test only (`Nager.Date, national only`) | unknown | partly |
| LU | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | test only (`sepa`) | catalogue only | catalogue only | catalogue only | test only (`Nager.Date, national only`) | test only (`wero`) | partly |
| LV | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | test only (`sepa`) | catalogue only | catalogue only | catalogue only | test only (`Nager.Date, national only`) | unknown | partly |
| MT | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | test only (`sepa`) | catalogue only | catalogue only | catalogue only | test only (`Nager.Date, national only`) | unknown | partly |
| NL | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | test only (`sepa`) | catalogue only | catalogue only | catalogue only | test only (`Nager.Date, national only`) | unknown | partly |
| PT | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | test only (`sepa`) | catalogue only | catalogue only | catalogue only | test only (`Nager.Date, regional`) | unknown | partly |
| SI | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | test only (`sepa`) | catalogue only | catalogue only | catalogue only | test only (`Nager.Date, national only`) | unknown | partly |
| SK | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | test only (`sepa`) | catalogue only | catalogue only | catalogue only | test only (`Nager.Date, national only`) | unknown | partly |
| BG | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | test only (`sepa`) | catalogue only | catalogue only | catalogue only | test only (`Nager.Date, national only`) | unknown | partly |
| CZ | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | test only (`sepa`) | catalogue only | catalogue only | catalogue only | test only (`Nager.Date, national only`) | unknown | partly |
| DK | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | test only (`sepa`) | catalogue only | catalogue only | catalogue only | test only (`Nager.Date, national only`) | unknown | partly |
| HU | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | test only (`sepa`) | catalogue only | catalogue only | catalogue only | test only (`Nager.Date, national only`) | unknown | partly |
| PL | unavailable | test only (`ksefFa3`) | test only (`pl_ksef`) | unknown | unknown | test only (`sepa`) | test only (`pl.invoice_mentions reverse-charge`) | unknown | unknown | test only (`Nager.Date, national only`) | unknown | partly |
| RO | unavailable | test only (`ciusRo`) | test only (`ro_efactura`) | unknown | unknown | test only (`sepa`) | unknown (`postal layout only`) | unknown | unknown | test only (`Nager.Date, national only`) | unknown | partly |
| SE | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | test only (`sepa`) | catalogue only | catalogue only | catalogue only | test only (`Nager.Date, national only`) | unknown | partly |
| CH | test only (`ch.vat_filing ech-0217-2`) | test only (`en16931Ubl`) | unknown | unknown | unknown | test only (`ch`) | test only (`ch.invoice_mentions clauses-no-mention`) | unknown | test only (`ch.archive gebuev-art-4`) | test only (`Nager.Date, regional`) | test only (`ch.payment_slip six-qr-bill-2.3`) | partly |
| NO | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | test only (`sepa`) | catalogue only | catalogue only | catalogue only | test only (`Nager.Date, national only`) | unknown | partly |
| GB | test only (`gb.vat_filing mtd-bridging-csv`) | test only (`en16931Ubl`) | unknown | test only | unavailable | test only (`uk`) | test only (`gb.invoice_mentions clauses-no-mention`) | not applicable (`readable-handover`) | test only (`gb.archive readable-handover`) | test only (`Nager.Date, regional`) | unknown | partly |
| US | not applicable (`sales_tax`) | test only (`en16931Ubl`) | unknown | unknown | unknown | test only (`us`) | test only (`us.invoice_mentions clauses-no-mention`) | not applicable (`readable-handover`) | test only (`us.archive readable-handover`) | test only (`Nager.Date, regional`) | unknown | none |
| CA | test only (`ca.vat_filing gst34-fpz500-csv`) | test only (`en16931Ubl`) | unknown | unknown | unknown | test only (`ca`) | test only (`ca.invoice_mentions eta-169-4`) | not applicable (`readable-handover`) | test only (`ca.archive readable-handover`) | test only (`Nager.Date, regional`) | unknown | partly |

32 countries, 11 with an installed module. Cells: 5 not applicable, 55 unknown, 7 unavailable, 117 test only, 168 catalogue only.
<!-- END GENERATED COVERAGE -->
