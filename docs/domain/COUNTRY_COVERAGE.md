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
  `counter_readiness_v1`).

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
success never proves production. The detail in brackets is the fact the cell rests on: the module and format version of
the VAT writer, the format and connector of the e-invoice, the first day of an e-invoicing mandate. The last column says
whether the country's own reference rows are confirmed against their source (`tax_reference.confirmed`): all, partly,
none, or no rows.

No private installation detail appears here: whether a connector is configured, or a till commissioned, is the
installation's own and is shown only inside the application.

<!-- BEGIN GENERATED COVERAGE (dart run tool/build_country_coverage.dart) -->
| country | VAT filing | e-invoice generation | e-invoice transmission | counter, no register obligation | counter, register required | reference confirmed |
|---|---|---|---|---|---|---|
| AT | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | partly |
| BE | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | partly |
| CY | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | partly |
| DE | test only (`de.vat_filing elster-ustva-v11`) | test only (`en16931Ubl`) | test only (`peppol, mandate from 2025-01-01`) | test only | test only | partly |
| EE | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | partly |
| ES | test only (`es.vat_filing aeat-303-2026`) | test only (`facturX`) | test only (`es_verifactu`) | test only | unavailable | partly |
| FI | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | partly |
| FR | test only (`fr.vat_filing edi-tva-ca3-infent`) | test only (`en16931Cii`) | test only (`fr_pa`) | test only | test only | partly |
| GR | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | partly |
| HR | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | partly |
| IE | unavailable | test only (`en16931Ubl`) | unknown | unknown | unknown | partly |
| IT | test only (`it.vat_filing lipe-ivp18`) | test only (`fatturaPa`) | test only (`it_sdi`) | unavailable | unavailable | partly |
| LT | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | partly |
| LU | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | partly |
| LV | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | partly |
| MT | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | partly |
| NL | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | partly |
| PT | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | partly |
| SI | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | partly |
| SK | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | partly |
| BG | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | partly |
| CZ | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | partly |
| DK | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | partly |
| HU | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | partly |
| PL | unavailable | test only (`ksefFa3`) | test only (`pl_ksef`) | unknown | unknown | partly |
| RO | unavailable | test only (`ciusRo`) | test only (`ro_efactura`) | unknown | unknown | partly |
| SE | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | partly |
| CH | test only (`ch.vat_filing ech-0217-2`) | test only (`en16931Ubl`) | unknown | unknown | unknown | partly |
| NO | catalogue only | catalogue only | catalogue only | catalogue only | catalogue only | partly |
| GB | test only (`gb.vat_filing mtd-bridging-csv`) | test only (`en16931Ubl`) | unknown | unknown | unknown | partly |
| US | not applicable (`sales_tax`) | test only (`en16931Ubl`) | unknown | unknown | unknown | none |
| CA | test only (`ca.vat_filing gst34-fpz500-csv`) | test only (`en16931Ubl`) | unknown | unknown | unknown | partly |

32 countries, 11 with an installed module. Cells: 1 not applicable, 19 unknown, 6 unavailable, 29 test only, 105 catalogue only.
<!-- END GENERATED COVERAGE -->
