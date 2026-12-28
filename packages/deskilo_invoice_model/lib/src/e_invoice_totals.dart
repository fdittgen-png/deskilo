// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';

import 'commercial_deposit.dart';
import 'goods_free_of_vat.dart';
import 'invoice.dart';
import 'invoice_line_cash.dart';
import 'national_invoice_rules.dart';
import 'vat_compliance.dart';
import 'vat_rate.dart';
import 'vat_regime.dart';

/// #1154 — the figures a structured e-invoice states, computed ONCE.
///
/// The CII (Factur-X) and UBL builders opened with the same twenty
/// lines: the tax category, the exemption code and mention, the
/// charges, the VAT breakdown and its sums, the prepaid amount. Two
/// copies of the totals rule is how the two documents of one invoice
/// come to disagree; this is the one place both read.
class EInvoiceTotals {
  const EInvoiceTotals({
    required this.regime,
    required this.category,
    required this.exemptionCode,
    required this.exemptionText,
    required this.charges,
    required this.chargesCents,
    required this.breakdown,
    required this.netCents,
    required this.taxCents,
    required this.prepaidCents,
    required this.supplies,
    required this.supplyBreakdown,
    required this.moneyCents,
  });

  final VatRegime regime;

  /// #895 — a reverse-charged document is category AE whatever the
  /// seller's own regime says: the tax is the customer's.
  /// #985 — or the counterparty's category (G, E) when it decided.
  final String category;
  final String exemptionCode;

  /// The exemption code of [total]: goods sold inside the Union have one of their own, whatever else the document holds.
  String exemptionCodeOf(InvoiceVatTotal total) => total.category == uncl5305UnionGoods ? vatexUnionGoods : exemptionCode;
  final String exemptionText;

  /// The positive positions — what is charged — and the lines that take a
  /// deposit off them; on a credit note its [supplies].
  final List<InvoiceLine> charges;
  final int chargesCents;
  final List<InvoiceVatTotal> breakdown;
  final int netCents;
  final int taxCents;

  /// The credits already on the document, as a positive amount; a deposit
  /// taken off is none, its line is among the [charges]. On a credit note
  /// only what is money, [moneyCents].
  final int prepaidCents;

  /// #1919 — the lines that are SUPPLIES or their reversals, in document
  /// order: charges (positive) and negative lines that name a VAT rate
  /// (an avoir gives back the VAT of what it cancels, 0156), on a credit
  /// note also those without a rate that are no money
  /// ([InvoiceStatedLines.statedLines]). The UBL renders exactly these as
  /// lines; CII keeps [charges]/[prepaidCents] on an invoice.
  final List<InvoiceLine> supplies;

  /// The VAT breakdown of [supplies] only: the issued breakdown when the
  /// invoice carries one (0156 already counts a rated reversal and never
  /// a 0 % money line), else computed from the supplies.
  final List<InvoiceVatTotal> supplyBreakdown;

  /// Money moving, as a positive amount: negative lines with NO rate —
  /// a payment received or a credit balance applied (#1919: not every
  /// negative line is a payment). On an invoice only a rated one reverses a
  /// supply; on a credit note the kind of the line decides.
  final int moneyCents;
}

/// BT-32 — the tax registration an exempt [seller] without a VAT number states:
/// its registration number, without the spaces it is printed with. Empty for
/// everyone else: a VAT number (BT-31) says it already, and a seller outside the
/// scope of VAT is named by its legal registration alone (BT-30).
String sellerTaxRegistrationOf(InvoiceParty seller) =>
    vatRegimeFromWire(seller.vatRegime).acceptsTaxRegistration &&
        seller.vatId.isEmpty
    ? seller.legalId.replaceAll(' ', '')
    : '';

/// Whether [line] takes money off without taking a deposit off.
bool _isCredit(InvoiceLine line) => line.amountCents < 0 && !line.takesBack;

/// The figures of [invoice] as every structured document states them, from its lines and its issued VAT breakdown.
EInvoiceTotals eInvoiceTotalsOf({
  required Invoice invoice,
  required InvoiceParty seller,
  required InvoiceParty buyer,
  required TaxReferenceSet reference,
  required NationalInvoiceRules rules,
}) {
  final regime = vatRegimeFromWire(seller.vatRegime);
  final category = invoice.counterpartyCategory.isNotEmpty
      ? invoice.counterpartyCategory
      : regime.taxCategoryCode;
  final credit = invoice.isCreditNote;
  final (:supplies, :money) = invoice.statedLines;
  final charges = credit
      ? supplies
      : invoice.lines.where((l) => l.amountCents > 0 || l.takesBack).toList(growable: false);
  final supplyBreakdown = invoice.vatTotals.isNotEmpty
      ? invoice.vatTotals
      : vatTotalsOf([
          for (final line in supplies)
            (amountCents: line.amountCents, vatPercent: line.vatPercent),
        ], zeroCategory: category, reference: reference, unratedReversals: credit);
  final breakdown = credit ? supplyBreakdown : vatBreakdownOf(invoice, zeroCategory: category, reference: reference);
  final moneyCents = -money.fold(0, (sum, l) => sum + l.amountCents);
  return EInvoiceTotals(
    regime: regime,
    category: category,
    exemptionCode: exemptionCodeForCategory(category, seller.country, regime, rules),
    exemptionText: exemptionMentionFor(
      category: category,
      sellerCountry: seller.country,
      reasons: (seller: seller.taxExemptionReason, buyer: buyer.taxExemptionReason),
      regime: regime,
      reference: reference,
      rules: rules,
    ),
    charges: charges,
    chargesCents: charges.fold(0, (sum, l) => sum + l.amountCents),
    breakdown: breakdown,
    netCents: breakdown.fold(0, (sum, t) => sum + t.netCents),
    taxCents: breakdown.fold(0, (sum, t) => sum + t.vatCents),
    prepaidCents: credit
        ? moneyCents
        : -invoice.lines.where(_isCredit).fold(0, (sum, l) => sum + l.amountCents),
    supplies: supplies,
    supplyBreakdown: supplyBreakdown,
    moneyCents: moneyCents,
  );
}
