# Adding a country

How a maintainer extends DesKilo to a country, and how the country is taken out again. What each country
can do in this build is the generated [country coverage table](../domain/COUNTRY_COVERAGE.md); this guide is how a
row of that table changes. The decisions behind it are
[ADR 0041](../decisions/0041-vat-values-are-reference-data.md) (tax values are reference data),
[ADR 0043](../decisions/0043-features-can-be-available-by-country.md) (features by country),
[ADR 0050](../decisions/0050-jurisdiction-add-ons-are-trusted-compiled-modules-selected-by-capability.md) (country
add-ons are compiled modules selected by capability) and
[ADR 0052](../decisions/0052-an-organisation-is-businesses-of-one-customer.md) (site or house).

A country is never "supported" as a whole. Each operation (VAT filing, e-invoice generation, e-invoice
transmission, the counter with and without a fiscal register) has its own status, derived from what is in the
tree: see [the words](../domain/COUNTRY_COVERAGE.md#the-words). Nothing in this guide adds a registry or a
compliance flag.

The whole path is traced with a country that exists only in a test, `ZZ`, in
`test/tool/country_extension_trace_test.dart`; each step below names the group of that file that runs it.

## Data or rule

A country is mostly data. Write code only for what data cannot say.

| what | kind | where it lives | how it changes |
|---|---|---|---|
| The catalogue: currency, time zone, wallets, paper | data | the `country` rows of the tax reference, generated into `lib/core/country/country_seed.g.dart` | a row in `assets/instance/tax_reference.json`, then `dart run tool/build_tax_reference_seed.dart` (and `--migration` for the server's copy) |
| Postal countries and subdivisions | data | the `postal_country` and `subdivision` rows, generated into `lib/core/country/postal_geography_seed.g.dart` | the same |
| Rates, tax points, exemption texts, VAT id patterns, mandates, issuing gates, form boxes, account maps, rate splits | data | the `tax_reference` rows (ADR 0041), each with a validity, a source and a `confirmed` flag | the same; the platform owner can also write them in the reference editor |
| What the counter may do per country and regime | data | `counter_country_operations`, written by migrations, read through `counter_readiness_v1` | a migration |
| Evidence that an implementation works | data | `docs/product/capabilities.json` | a record, then `dart run tool/capability_evidence.dart` |
| How a file, a document, an address or an archive is written | rule | a contribution in `packages/deskilo_jurisdiction_<cc>/`, registered in a composition list | code, reviewed like code |
| What several countries share (a standard, a common serializer) | rule | `packages/deskilo_jurisdiction_standards/` | code; a file used by one country only does not belong there |

The lints hold this line: `test/lint/tax_literals_test.dart` refuses a rate, threshold or country list in the VAT
code; `test/lint/country_literals_test.dart` counts every two-letter country code outside the add-ons and lets the
count only fall; `test/lint/jurisdiction_importers_test.dart` lets only the composition lists import a country's
package; `test/lint/jurisdiction_api_boundary_test.dart` keeps the contract and the add-ons free of the application,
the clock and the network; `test/lint/standards_not_single_country_test.dart` keeps the standards package shared.

## The steps

### 1. Shared reference data

Add the country's `country` row, its postal rows and, where known, its rates, tax point, issuing gate and mandate.
No code changes. The coverage table then reads:

- outside the catalogue: **unknown** in every operation;
- in the catalogue with no module installed: **catalogue only** in every operation;
- once a module is installed: VAT filing is **unavailable** when the reference has VAT rates and no writer is
  installed, and **unknown** when it has none (never "not applicable" unless the issuing gate says the country taxes
  sales).

Reference rows arrive unconfirmed. The table's reference column says whether a country's rows are confirmed; only a
tax professional's review sets the flag. Trace: *shared reference data is configuration*.

### 2. Optional regional exceptions

A regional rule is also data. A tax levied inside a combined rate (a provincial sales tax) is one `rate_component`
row: the components add up to the rate, and the invoice total never moves. A second, different split of the same rate
on a common day is refused when it is written (`rate_component_conflict`). The region an invoice requires is a fact of
the country's postal layout (`requiredOnInvoice`), carried to the server by `postal_region_rules()`, which
`dart run tool/build_postal_region_rules_sql.dart` prints for a new migration. The decision table is
[regional exceptions](../domain/contracts/regional-exceptions.md). Trace: *an optional regional exception is one
reference row*.

### 3. An existing standards implementation

Before writing a module, check whether a standard already covers the operation. With no national invoice profile,
an e-invoice is written in EN 16931 (UBL or CII), and a stated e-invoicing mandate with no national platform goes
through the Peppol connector. Neither needs code for the country. Trace: *an existing standards implementation writes
its e-invoice with no module of its own*.

### 4. One custom contribution

Where the country needs its own file or document, write it as a contribution:

1. Create `packages/deskilo_jurisdiction_<cc>/` (lower-case country code), depending on `deskilo_jurisdiction_api`,
   `deskilo_jurisdiction_standards` where it uses them, and `xml` only where it writes XML.
2. Add it to the dependencies in `pubspec.yaml`.
3. Implement the contribution and give it a descriptor:
   - `moduleId` starts with the country code (`fr.vat_filing`);
   - `capabilityId` is the existing name of what it provides (`vat_filing.FR`, `invoice_profile.<format>`);
   - `contractVersion` is the current constant of its capability;
   - `implementationVersion` and `formatVersion` are not empty, and the implementation version moves with the
     goldens when the bytes change.
4. Register it in the one composition list of its kind:

| capability | contribution | composition list | contract version |
|---|---|---|---|
| VAT filing | `VatFilingContribution` | `lib/features/money/application/jurisdiction/installed_vat_filings.dart` | `jurisdictionContractVersion` |
| invoice profile | `InvoiceProfileContribution` | `lib/features/money/application/jurisdiction/installed_invoice_profiles.dart` | `invoiceProfileContractVersion` |
| invoice mentions, legal forms | `InvoiceMentionsContribution` | `lib/core/jurisdiction/installed_invoice_mentions.dart` | `invoiceMentionsContractVersion` |
| archive | `ArchiveContribution` | `lib/core/jurisdiction/installed_archives.dart` | `archiveContractVersion` |
| registers | `RegisterContribution` | `lib/core/jurisdiction/installed_registers.dart` | `registersContractVersion` |
| accounting format | `AccountingFormatContribution` | `lib/core/jurisdiction/installed_accounting_formats.dart` | `accountingFormatContractVersion` |
| payment slip | `PaymentSlipContribution` | `lib/core/jurisdiction/installed_payment_slips.dart` | `paymentSlipContractVersion` |
| postal layout | `PostalLayoutContribution` | `lib/core/jurisdiction/installed_postal_layouts.dart` | `postalLayoutContractVersion` |
| bank statement | `BankStatementContribution` | `lib/core/jurisdiction/installed_bank_statements.dart` | none: it carries no descriptor yet (#5324) |

The host asks the resolver (`lib/core/jurisdiction/jurisdiction_resolver.dart`) for a capability. No provider, two
providers, or a provider written against another contract version is an explicit refusal, never a fallback country.
A new national e-invoice connector is an `EInvoiceProvider` (`lib/features/money/domain/einvoice_providers.dart`) whose
wire name starts with the country (`it_sdi`), with its server half under `supabase/functions/send-e-invoice/connectors/`.

Trace: *one custom contribution* registers a VAT filing writer for `ZZ` in a test composition, saves through the
host's own seam (`SaveVatFilingFile`), and shows the cell turn **test only** with the module and format version. The
production composition never names it.

### 5. Evidence

The repository's tests make an operation **test only**, nothing more. A recorded record in
`docs/product/capabilities.json` carries the fingerprint of its capability's `component` files; when a component file
changes, the record turns **stale** and the table says so. A new invoice profile's source must sit inside the
component of `einvoice.generate`, or a change to it would leave a recorded proof looking current. **Qualified** comes
only from a per-country record: today a `counter_country_operations` row a professional confirmed. A capability-wide
record names no country and never qualifies one, and a sandbox record stays **test only**.

After a change, regenerate and commit:

```
dart run tool/capability_evidence.dart
dart run tool/build_country_coverage.dart
```

Trace: *a recorded proof whose component moved reads stale, never qualified*.

### 6. Removal

Removing a country's module is an installation decision, not only a source edit.

1. Take it out of its composition list. The resolver then refuses the operation (`unknownJurisdiction`), and the
   coverage reads **unavailable** or **unknown** again.
2. Run `dart run tool/jurisdiction_removal_check.dart deskilo_jurisdiction_<cc>`. It reports another package or
   application file that still needs the package. Without facts it exits 3: nothing found, not a proof.
3. Run it again with `--facts`, the operator's answer of `jurisdiction_removal_facts_installation_v1` for the whole
   installation: an enabled capability, a transmission that could still complete or a correction route still
   needed blocks the removal. A one-space answer is never a proof for the installation.
4. What was written and sent before stays readable: every generated file carries its producer's provenance (module,
   implementation, contract and format version, capability), and a transmission through a connector that is no longer
   offered decodes with its provider read as unknown, its receipt and its document hash.

Trace: *its removal*. `test/core/jurisdiction/retired_italy_test.dart` runs the same on a real country.

## Site or house

A business has one country, one currency and one clock (ADR 0052). Adding a country to the product does not make it
a business's second country:

- **Site**: the same country and currency as the business. It is an address of that business, under its rules.
- **House**: another country or another currency. A business of its own in the organisation, with its country's rules,
  its currency and its own books, created with **Add a house abroad**.

A site abroad in the business's own currency stays a site, and its country's rules (issuing gate, mentions, paper,
language) follow the site: the issuer country is the site's. A site abroad in another currency counts as a house: an
invoice for its members is refused when it is issued (`seller_site_needs_house`) until a house is added for it. A site
is never refused when it is written, and existing sites stay valid. A country's coverage is therefore read for the
issuer country of the document: the house's, or the site's for a site abroad.

## The checks

| check | fails when |
|---|---|
| `test/lint/country_registration_test.dart` | a national package is missing from `pubspec.yaml` (or the reverse); a contribution a package declares is in no composition list, or in two; a capability has two providers; a module id is used twice; a descriptor names another contract version, another capability prefix or another country than its module; an invoice profile sits outside the component of `einvoice.generate` |
| `test/tool/country_extension_trace_test.dart` | the trace of `ZZ` no longer holds: data changes the coverage, a regional split is refused twice, a standard writes without a module, a duplicate or an old contract is refused, removal refuses again and keeps the history readable |
| `test/tool/country_coverage_table_test.dart` | `docs/domain/COUNTRY_COVERAGE.md` differs from its sources |
| `test/core/jurisdiction/fake_country_host_path_test.dart` | a test country can no longer be saved through the host without an edit to the money feature |
| `test/core/jurisdiction/retired_italy_test.dart` | retiring a real country's modules breaks another country or the history |
| `test/lint/jurisdiction_removal_check_test.dart` | the removal check stops saying no where it should |
| `test/lint/postal_region_rules_sql_test.dart` | the server's region rules differ from the installed postal layouts |

## Not yet here

- Evidence recorded per country rather than per capability, and the further operations (banking, documents,
  exports, archive, holidays, payments) in the coverage table: issue #5307.
- The same reason and next action in setup, Add house, the connector settings and the till: issue #5305.
