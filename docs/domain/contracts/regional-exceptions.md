<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->
# Regional exceptions — which rule applies to an operation, and why

## Baseline

- Refs: #5117 (this page), #3660 (international readiness), #4105 (the region an invoice requires), #2539 (the split of a combined rate as reference data), #5114 (dated tax rules), #5295 (the rule identifiers frozen at issue), #4536 (subdivisions), #5113 (one issuer country per business)
- Canonical sources: `supabase/schema/functions/invoice_region_missing.sql` and `supabase/schema/functions/postal_region_rules.sql` (the region rule, generated from the installed postal layouts by `lib/core/jurisdiction/installed_postal_layouts.dart`), `supabase/schema/functions/vat_percent_components_on.sql`, `supabase/schema/functions/vat_components_entry.sql` and `supabase/schema/functions/rate_component_conflict.sql` and `supabase/schema/functions/rate_component_one_split.sql` (the split of a combined rate, and the guard every write of it passes), `packages/deskilo_vat_declaration/lib/src/vat_components.dart` and `packages/deskilo_tax_reference/lib/src/tax_reference_queries.dart` (the app's twins), `docs/decisions/0041-vat-values-are-reference-data.md`, `docs/decisions/0050-jurisdiction-add-ons-are-trusted-compiled-modules-selected-by-capability.md`, `docs/decisions/0052-an-organisation-is-businesses-of-one-customer.md`
- Two pilot operations: the region an invoice requires of its parties, and the taxes inside a combined rate. Every other regional rule is out of this page until it has a decision table of its own.

## Concepts and identity

| concept | meaning | identity |
|---|---|---|
| operation | the act a rule is asked about: issuing an invoice, splitting the tax of an invoice line | the server function that decides it |
| authoritative input | a fact the decision reads: the issuer's country, the buyer's country, the subdivision written in an address, the combined rate, the day | a column or argument of the deciding function; never the device locale or the language of the interface |
| national requirement | what the issuer's country asks of every invoice it issues | the issuer country's postal layout (`requiredOnInvoice`: `none`, `seller`, `everyParty`), carried to the server by `postal_region_rules()` |
| regional addition | the taxes a subdivision levies inside a combined rate (QST in Quebec, a provincial sales tax) | one `rate_component` row of the tax reference store: country, key, validity, source |
| precedence | which of two rules answers when both could | stated per operation below; never "the most specific wins" by default |

## Relationships and cardinalities

| question | answer | qualification |
|---|---|---|
| Does a subdivision written in an address choose the tax of a line? | no | the components are chosen by the issuer's country and the combined rate; the rate itself comes from the catalogue the business keeps |
| For one country, rate and day, how many splits answer? | none or one | none: the rate is stated as one tax; two in force on a common day are refused when the second is written (1226) |
| Does a regional addition replace the national rate? | no | it supplements it: the components add up to the combined rate, and the invoice total never moves |
| For one invoice, whose country decides the region it requires? | the issuer's | a buyer abroad is never asked for a region; a buyer whose address names no country is domestic |
| Is the same subdivision code in two countries one rule? | no | every rule is keyed by country first: `MI` is Milan in Italy and Michigan in the United States, `US-CA` is not `CA` |
| Can a business preference change either rule? | no | neither is a configurable default; the platform owner changes the reference data, with a source and a validity |

## States and transitions

Declared states: `stored`, `in force`, `ended`.

A `rate_component` value is `stored` from its start, `in force` on the days its validity covers and `ended` after its end. A new version of the same key ends its predecessor on the day it starts.

| from | event | guard | to | effects |
|---|---|---|---|---|
| (none) | the platform owner writes a split | no other key of the country splits the same rate differently on a common day | `stored` | the row, with its source and validity; the audit line |
| (none) | the platform owner writes a split | another key splits the same rate differently on a common day | (none) | refused with DKL02 `rate_component_conflict`, naming the other key; nothing is written |
| `stored` | its first day comes | always | `in force` | invoices whose tax point falls on its days read it |
| `in force` | a new version of the same key starts | always | `ended` | invoices already issued keep the split they froze |
| `ended` | its validity is reopened | another key splits the same rate differently on a day it would regain | `ended` | refused with DKL02 `rate_component_conflict`; nothing changes |

## Invariants

| rule | enforced by |
|---|---|
| The region an invoice requires is the issuer country's national requirement: the seller's own region (`seller`, `everyParty`), and a domestic buyer's (`everyParty`) | `invoice_region_missing`, read by `invoice_essentials_missing`; the Demo's twin `invoiceRegionMissing` |
| A buyer abroad is never refused for a region | the same |
| The split of a combined rate is read on the line's tax point, the latest start of the rows in force answering | `vat_percent_components_on`, `vat_components_entry`; the preview's `vatComponentsOf` reads the same way |
| One split per country, rate and day | the trigger `rate_component_one_split` on `tax_reference` through `rate_component_conflict` (1226), on every insert and on an update that reopens a value or changes its split; the editor's form through `rateComponentConflict`, with the same words |
| A country with no split states the rate as one tax | `vat_percent_components_on` answers nothing |
| An issued invoice keeps the split it froze | `vat_totals` is written at issue and never recomputed; the rule identifiers and the controlling day are added to the legal snapshot by #5295 |

## Processing

| step | actor | guard | effect | recovery |
|---|---|---|---|---|
| write a split | the platform owner, in the tax reference editor | the form's checks, then the server's | the row is stored, or the form names the competing key | end the competing value first, or start the new one the day it ends: an effective-date change |
| preview an invoice | a member | none | the same reasons the server gives: a missing region by key, the split read as the server reads it | complete the address |
| issue an invoice | the server | `invoice_essentials_missing` | a missing region refuses the issue and names whose; the split is frozen in `vat_totals` | complete the address and issue again |

## Evidence

- `supabase/tests/database/446_region_required_on_invoice.sql`: the region rule per country, a buyer abroad, a missing region.
- `test/core/jurisdiction/invoice_region_missing_test.dart`: the Demo's twin answers the server's rule for every country of its data.
- `supabase/tests/database/914_regional_rate_component_precedence.sql`: two subdivisions of one country refused, the same abbreviation in another country, the same split, a version of the same key, an effective-date change, a country with no override.
- `test/features/money/regional_rate_component_precedence_test.dart`: the form refuses what the server refuses with the same words, the preview's reading order, the server's refusal read back.
- `supabase/tests/database/806_dated_tax_rules.sql`: the split read on the tax point across two adjacent versions.
- `supabase/tests/database/810_legal_snapshot_names_tax_rules.sql`: an issued invoice's legal snapshot names the gate row and the component row it read, with their days, and a later refresh changes none of it.
- `supabase/tests/database/870_credit_note_names_tax_rules.sql`: a credit note names the component rows in force on the tax point of the invoice it corrects, and no gate; after a refresh, the next credit note names the new row.
