// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4162 (X1.B) -- what the structured invoice (CII, UBL) states for a line
// that carries the commercial contract: the exact quantity with its reviewed
// UN/ECE unit code, the entered net unit price with the quantity it is quoted
// for, and the net the server froze. A legacy line is not asked about: its
// writers are unchanged.
//
// What cannot be stated exactly is refused, never defaulted: a line the reader
// cannot interpret, a unit without its UN/ECE code, a source kind not acted
// on, a correction (no producer writes one yet), and a price entered gross
// whose net price no eight-place decimal reproduces (`netPriceOfGross`).
// A credit-note line names the invoice line it credits and is stated as what
// it credits: its quantity and its net positive, as a 381 document states them.
// The line that takes a deposit off is the one line below zero: a quantity below
// zero at a price above zero, on the invoice and on its credit note alike.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart' show visibleForTesting;

import 'commercial_deposit.dart';
import 'commercial_line_snapshot.dart';
import 'invoice.dart';
import 'invoice_line_commercial.dart';

/// The UN/ECE code for "one", which a line states when its unit has no code of its own.
const pieceUnitCode = 'C62';

/// The facts a structured writer states for one commercial line.
class StructuredCommercialLine {
  const StructuredCommercialLine({
    required this.quantity,
    required this.unitCode,
    this.unitLabel = '',
    required this.netCents,
    required this.unitPrice,
    required this.baseQuantity,
    required this.baseUnitCode,
    this.creditsLineId = '',
  });

  /// Exact decimal text of the quantity.
  final String quantity;

  /// The reviewed UN/ECE code of the unit.
  final String unitCode;

  /// The unit as the document prints it ('kg', 'h').
  final String unitLabel;

  /// The line's tax-exclusive amount, frozen by the server (BT-131).
  final int netCents;

  /// The entered net price (BT-146) as exact decimal text, at least as many
  /// places as the currency has.
  final String unitPrice;

  /// The quantity the price is quoted for (BT-149), or null when it is one.
  final String? baseQuantity;
  final String baseUnitCode;

  /// On a credit note, the line of the preceding invoice this one credits.
  final String creditsLineId;
}

/// The structured facts of [line], null for a legacy line; throws
/// [CommercialOutputBlocked] for a commercial line that cannot be stated.
StructuredCommercialLine? structuredCommercialLine(
  InvoiceLine line, {
  required bool creditNote,
  required String currency,
}) {
  final commercial = line.commercial;
  if (commercial == null) return null;
  // #4162 -- a credit note's line credits one line (positive quantity,
  // negated net, 1043); any other line charges (positive net).
  final credits = commercial is CommercialLineV1 && commercial.creditsLineId.isNotEmpty;
  final deduction = line.deductsDeposit;
  if (commercial is! CommercialLineV1 ||
      credits != creditNote ||
      commercial.isCorrection ||
      !commercial.exportable ||
      // the net as the document states it: below zero only for a deposit taken off
      (credits != deduction ? commercial.amounts.netMinor > 0 : commercial.amounts.netMinor < 0) ||
      commercial.amounts.currency != currency.trim().toUpperCase() ||
      commercial.unitPrice.currency != commercial.amounts.currency) {
    throw const CommercialOutputBlocked();
  }
  final base = commercial.unitPrice.baseQuantity;
  final net = commercial.amounts.netMinor.abs();
  final unitPrice = commercial.unitPrice.gross
      ? netPriceOfGross(
          net: net,
          quantity: commercial.quantity.text,
          baseQuantity: base.text,
          exponent: exponentOf(currency),
        )
      : _atLeastCurrencyPlaces(
          // BR-27: the price is above zero, the quantity carries the sign
          deduction ? commercial.unitPrice.amount.text.replaceFirst('-', '') : commercial.unitPrice.amount.text,
          exponentOf(currency),
        );
  if (unitPrice == null) throw const CommercialOutputBlocked();
  final unitCode = commercial.unit.hasStructuredCode ? commercial.unit.unEceCode : pieceUnitCode;
  return StructuredCommercialLine(
    quantity: deduction ? '-${commercial.quantity.text}' : commercial.quantity.text,
    unitCode: unitCode,
    unitLabel: commercial.unit.label,
    netCents: credits ? -commercial.amounts.netMinor : commercial.amounts.netMinor,
    creditsLineId: commercial.creditsLineId,
    unitPrice: unitPrice,
    baseQuantity: base.text == '1' ? null : base.text,
    baseUnitCode: unitCode,
  );
}

/// #4162 -- the structured net unit price of a price entered GROSS. The
/// producer froze the line's net from the gross (0996: gross = qty × price /
/// base, rounded half up to the minor unit; net = gross × 100 / (100 + rate),
/// rounded); the structured invoice states a NET price. This is the net
/// price with the fewest places, from the currency's own up to eight (the
/// most SdI and KSeF accept), whose quantity × price / base rounds half up
/// back to the frozen [net] exactly; null when none does, and the line is
/// then refused rather than stated with a price that contradicts its net.
@visibleForTesting
String? netPriceOfGross({
  required int net,
  required String quantity,
  required String baseQuantity,
  required int exponent,
}) {
  final q = ExactDecimal.parse(quantity);
  final b = ExactDecimal.parse(baseQuantity);
  final minor = BigInt.from(10).pow(exponent);
  final target = BigInt.from(net);
  for (var places = exponent; places <= 8; places++) {
    final scale = BigInt.from(10).pow(places);
    // price = net / 10^exponent × base / quantity, at [places] decimals
    final price = _halfUp(
      target * b.units * q.denominator * scale,
      minor * b.denominator * q.units,
    );
    // what that price states back, in minor units
    final stated = _halfUp(
      q.units * price * b.denominator * minor,
      q.denominator * scale * b.units,
    );
    if (stated == target) return _placesText(price, places);
  }
  return null;
}

/// [n] / [d] for non-negative values, rounded half up.
BigInt _halfUp(BigInt n, BigInt d) => (n * BigInt.two + d) ~/ (d * BigInt.two);

/// [units] at [places] decimals: 123456, 4 → '12.3456'.
String _placesText(BigInt units, int places) {
  if (places == 0) return '$units';
  final digits = units.toString().padLeft(places + 1, '0');
  final cut = digits.length - places;
  return '${digits.substring(0, cut)}.${digits.substring(cut)}';
}

String _atLeastCurrencyPlaces(String text, int places) {
  if (places == 0) return text;
  final dot = text.indexOf('.');
  final have = dot < 0 ? 0 : text.length - dot - 1;
  if (have >= places) return text;
  return '${dot < 0 ? '$text.' : text}${'0' * (places - have)}';
}

/// #1091 -- the quantity and unit price a structured writer states for a
/// legacy line of [lineNet]: its declared [declared] quantity when the net
/// divides by it (quantity × price is then exactly the net), else one; a
/// negative net is a negative quantity at a positive price (BR-27).
({int quantity, int unitCents}) legacyStatedQuantity(int declared, int lineNet) {
  final units = declared > 1 && lineNet.abs() % declared == 0 ? declared : 1;
  return (
    quantity: lineNet < 0 ? -units : units,
    unitCents: lineNet.abs() ~/ units,
  );
}
