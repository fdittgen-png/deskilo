// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// #4162 -- what one SAF-T sales line states. A commercial line states its
/// exact quantity, its UN/ECE unit code and its entered net price, with the
/// net the server froze, or is refused as in CII and UBL
/// (`structuredCommercialLine`); a legacy line keeps the #1091 integer that
/// divides its NET, in units of `UN`.
class SafTLine {
  factory SafTLine(InvoiceLine line, String currency) {
    final exact = structuredCommercialLine(
      line,
      creditNote: false,
      currency: currency,
    );
    final net = line.authoritativeNetCents;
    final legacy = legacyStatedQuantity(line.quantity, net.abs());
    return SafTLine._(
      givesBack: net < 0,
      netCents: net.abs(),
      vatCents: (line.amountCents - net).abs(),
      // the side of the amount says what is taken off, the quantity has no sign
      quantity: exact?.quantity.replaceFirst('-', '') ?? '${legacy.quantity}',
      unitOfMeasure: exact?.unitCode ?? 'UN',
      unitPrice: exact?.unitPrice ?? minorToText(legacy.unitCents, currency),
    );
  }

  const SafTLine._({
    required this.givesBack,
    required this.netCents,
    required this.vatCents,
    required this.quantity,
    required this.unitOfMeasure,
    required this.unitPrice,
  });

  /// Whether the line takes something off the document, a deposit or a cancelled rental (#5850): its amount is then a
  /// `DebitAmount`.
  final bool givesBack;

  /// The line's tax-exclusive amount (`CreditAmount` or `DebitAmount`), above zero.
  final int netCents;

  /// The line's tax (`TaxAmount`).
  final int vatCents;

  /// `Quantity`: the exact decimal, or the legacy integer.
  final String quantity;

  /// `UnitOfMeasure`: the reviewed UN/ECE code, or `UN`.
  final String unitOfMeasure;

  /// `UnitPrice`: the entered net price, or the legacy net per unit.
  final String unitPrice;
}
