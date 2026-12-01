<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->
# Commercial line — what a new line states exactly, and what a reader that cannot read it may never say

## Baseline

- Refs: #4162 (X1: versioned measurement and supply facts), #4155 (v2.2), #4165 (the first producer, standalone invoices), #4161 (the shared exact quantity), #3727 (old readers)
- Canonical sources: `packages/deskilo_invoice_model/lib/src/commercial_line_snapshot.dart` (the one decoder), `commercial_line_facts.dart` and `commercial_decimal.dart` beside it (the frozen facts, the exact decimal), `packages/deskilo_invoice_model/lib/src/invoice_line_commercial.dart` (what a reader may say), `packages/deskilo_invoice_model/lib/src/invoice_line_snapshot.dart` (where it is read), `packages/deskilo_money_kernel/lib/src/accounting_amount.dart` (the exact decimal)
- Delivered by checkpoint X1.A: the version 1 contract, its decoder and its readers; by X1.B: the structured invoice (CII, UBL). No producer writes the member yet (#4165 does); a legacy line, and the legacy monthly invoice, never carry it.

## Concepts and identity

| concept | meaning | identity |
|---|---|---|
| legacy line | a line of the monthly derivation: an integer `quantity` and an amount | none of its own; its position and kind |
| commercial line | a line issued under this contract: its facts are the optional `commercial` member of the line snapshot, version 1 | `line_id`, immutable, scoped to the seller; never a position, a label, an item id or a movement id |
| source reference | the commitment or document a line comes from, and its frozen source line: a quote line behind an invoice line, the original line behind a correction | `{kind, id, revision, line_id}`; the kinds `quote`, `commitment` and `invoice` are acted on, any other is kept readable |
| quantity | the entered quantity, an exact decimal | canonical text, at most six fractional and twelve integer digits |
| unit | what the quantity counts, frozen at issue | `{code, un_ece_code, label}`; the reviewed UN/ECE code is what a structured invoice needs |
| unit price | the entered price, not a total divided after rounding | `{amount, currency, basis, base_quantity}`; `basis` is `net` or `gross` |
| supply | what the line supplies, for the tax rules | `property`, `general` or `goods`; goods never inherits the immovable-property rule |
| authoritative amounts | the server's result in the issuer currency's minor units | `{currency, net_minor, tax_minor, gross_minor}` as text; net plus tax is gross |

## Relationships and cardinalities

| question | answer | qualification |
|---|---|---|
| How many commercial members does a line carry? | none or one | none is a legacy line, read as it always was |
| How many versions does a decoder read? | exactly one, version 1 | any other version is kept as raw facts |
| For one correction line, how many source lines? | exactly one, an `invoice` source | the correction has its own `line_id` and may carry a negative quantity; an ordinary line may not |
| Does the legacy integer `quantity` still mean something on a commercial line? | no | readers print the exact quantity and never the integer; the integer is only the old field's default |
| What does an integer reader see of a commercial line? | its legacy `quantity` 1 and `label` | since 1050 every line but exactly one piece carries its measure in that label, in the document's frozen language and format locale (`Consulting · 1,5 h × 80,00 EUR`), so a released reader that prints the integer prints a true line; the plain description is `commercial.description`, which this reader prints; issued rows are never rewritten |

## States and transitions

Declared states: `legacy`, `readable`, `unsupported`.

A line is `legacy` while it has no `commercial` member. A reader decides the other two by what it can interpret; the line itself never changes.

| from | event | guard | to | effects |
|---|---|---|---|---|
| `legacy` | read | no `commercial` member | `legacy` | the integer quantity and amounts, unchanged |
| (none) | read, version 1 | every fact present, exact and consistent | `readable` | the facts of the line, quantity as canonical text |
| (none) | read, another version, an unknown supply kind, or a fact that is missing, inexact or inconsistent | any of them | `unsupported` | the raw facts stay readable; no quantity is defaulted, nothing is issued, corrected, stocked out or exported from the line |

## Invariants

| invariant | enforcement |
|---|---|
| a quantity or a price never goes through a binary float or `toInt()` | `parseCommercialDecimal` reads plain decimal text with the kernel's exact decimal; more than six fractional digits is refused, never rounded |
| a quantity is positive, bounded, and negative only on a correction | `parseCommercialDecimal` and the `invoice` source rule of the decoder |
| a reader never prints a default quantity for a measured line | `InvoiceLine.quantityText`: the exact text, the raw text of an unsupported line, or nothing; never the integer |
| a credit note states the line it credits (#4162) | a credit-note line (`credits_line_id`, positive quantity, negated amounts) is stated on the 381 document as what it credits: its quantity and net positive, in CII and UBL alike, with a BT-127 note naming the credited invoice's line by its position there, in the document's language (`creditedLineNoteOf`). A credit note without lines no longer exists in CII (BR-16). A line that cites a line the credited invoice does not have, a credit-note line that credits nothing or has a positive net, or an invoice line that names a credited line is refused |
| the structured invoice states a commercial line exactly, or refuses it | CII and UBL write the exact quantity, the reviewed UN/ECE unit code, the entered net unit price with its base quantity and the frozen net (`structuredCommercialLine`); a price entered gross is stated by its net price (`netPriceOfGross`, #4162): the fewest places, from the currency's own up to eight, whose quantity × price / base rounds back to the frozen net, and never as BT-148, which is the price before a discount, not with tax. A line the reader cannot interpret, a unit without its code, a source kind not acted on, a correction, a gross price no net price of eight places reproduces, or a currency other than the invoice's is refused (`CommercialOutputBlocked`), never defaulted to `C62` or an integer. The national profiles state it from the same rule (#4162): FatturaPA's `Quantita` (two to eight places), `UnitaMisura` and `PrezzoUnitario`; KSeF FA(3)'s `P_8A`, `P_8B` and `P_9A` (a KOR correction states the change as a negative quantity at its positive price); the SAF-T book's `Quantity`, `UnitOfMeasure` (the UN/ECE code) and `UnitPrice`, each with the frozen net. What CII and UBL refuse, they refuse |
| unknown facts authorise nothing | `commercialFactsReadable` is false while a line is `unsupported`; a unit without its UN/ECE code or a source kind not acted on makes the line not `exportable` |
| the amounts are the server's | the decoder reads them as minor units from text, within what JSON carries exactly, and refuses a line whose net plus tax is not its gross; no reader recomputes them |
| a legacy line is unchanged | no `commercial` member: `invoiceLineFromSnapshot` is what it was |

## Processing

Reading only. `invoiceLineFromSnapshot` passes the `commercial` member to `commercialLineFromSnapshot`, which never throws. The document data (`report_data.dart`) prints the exact quantity with its unit and the entered unit price, and prints nothing for a line it cannot read. A producer (#4165) writes the member through the supported versioned command; this checkpoint adds no write.

Not delivered, and stated so: the server-side validation of a commercial line, the correction's use of the source line (no producer writes a correction yet, so corrections stay refused in the structured invoice), and the compatibility gate of old readers (#3727).

## Evidence

- `packages/deskilo_invoice_model/test/commercial_line_snapshot_test.dart`: legacy lines unchanged; 1.5 h and 0.750000 kg round trip; the six-decimal boundary; zero, negative, malformed and overflow; amounts that do not add up; zero- and three-decimal currencies; an unknown version and supply kind kept readable; a reader that prints no default quantity; future source kinds; a correction's source.
- `test/features/money/commercial_line_consumers_test.dart`: a printed line states its exact quantity, unit and entered price; a legacy line prints as before; an unsupported line prints no default; a structured invoice refuses a commercial line.
- `test/features/money/credit_note_structured_lines_test.dart`: a credit note's CII and UBL state its line positive with the credited line's note and positive totals; the note is in the words given; a legacy avoir states its line; a negative month that nets payments is unchanged; what cannot be cited is refused. `einvoice_samples_test.dart` writes the credit note in both syntaxes for KoSIT.
- `supabase/tests/database/654_legacy_label_states_the_measure.sql`: a fractional, a two-piece and a kilogram line carry their measure in the legacy label, in French, with the plain description kept; exactly one piece keeps its label; the label's locale is the row's frozen one; both documents verify; a credit line states its own measure; the decimal separator's fallbacks. `test/lint/format_locale_decimal_separator_test.dart`: the separator agrees with intl for every shipped format locale and every pair. `test/features/money/released_reader_measured_line_test.dart`: v1.0.3's own two reading lines print a true line; this reader prints the description and its own measure once.
- `test/features/money/commercial_line_from_the_future_test.dart`: a row from a newer server is read, printed raw and refused by every structured writer, SAF-T and the credit note.
- `test/features/money/commercial_structured_test.dart`: CII and UBL state 0.75 kg as `0.75` with `KGM`, the entered net price and the frozen net, with a base quantity when the price is quoted for more than one; the totals agree; every case that cannot be stated is refused; a legacy line stays `C62` and its integer.
- `test/features/money/national_exact_lines_test.dart`: FatturaPA, KSeF FA(3) and SAF-T state 0.75 kg exactly; a TD04 credit note states the 0.5 kg it credits, a KOR the change; the SAF-T lines sum exactly to the totals with decimal quantities; what CII and UBL refuse, they refuse. `einvoice_samples_test.dart` writes the measured line and its credit note for the SdI FPR12 1.2.3 and KSeF FA(3) 1-0E schemas.
- `test/features/money/einvoice_samples_test.dart` writes a measured-line sample in both syntaxes, validated by KoSIT in CI (`tool/einvoice/validate.sh`).
- Not tested yet, for want of a producer: the same fractional line end to end from the editor through the PDF and the structured invoice (with #4165), and the old-reader compatibility fixture (#3727).
