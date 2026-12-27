// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4162 -- what a reader may say of a line that carries the `commercial`
// contract. The integer [InvoiceLine.quantity] is the legacy field: on such a
// line it is NOT the quantity, so every reader asks here and never prints it.
import 'commercial_deposit.dart';
import 'commercial_line_snapshot.dart';
import 'invoice.dart';
import 'place_of_supply.dart' show uncl5305ReverseCharge;
import 'vat_rate.dart';

extension InvoiceLineCommercial on InvoiceLine {
  /// The interpreted facts, or null on a legacy line or one this reader cannot
  /// interpret.
  CommercialLineV1? get exactFacts => switch (commercial) {
    final CommercialLineV1 v1 => v1,
    _ => null,
  };

  /// The line's stable id (`commercial.line_id`): what the stock movements and the frozen track IDs name it by.
  /// Null on a legacy line.
  String? get commercialLineId => exactFacts?.lineId;

  /// A commercial line this reader cannot interpret: it authorises no issue,
  /// correction, stock-out or export, and shows no default quantity.
  CommercialLineUnsupported? get unsupportedFacts => switch (commercial) {
    final CommercialLineUnsupported u => u,
    _ => null,
  };

  /// The quantity a reader may print: the exact decimal of a commercial line,
  /// the legacy integer of every other, and null for a commercial line it
  /// cannot read and has no plain text for (never the integer default).
  String? get quantityText => switch (commercial) {
    null => '$quantity',
    final CommercialLineV1 v1 => v1.quantity.text,
    final CommercialLineUnsupported u => u.rawQuantity,
  };

  /// The net the server froze on a commercial line it can interpret, in
  /// minor units; null on a legacy line (and on one this reader cannot
  /// interpret), whose net a reader derives from its gross as it always did.
  /// A reader that has the frozen net never recomputes a different one.
  int? get frozenNetMinor => exactFacts?.amounts.netMinor;

  /// The line's net in minor units: the frozen net of a commercial line,
  /// else the legacy split of its gross at its rate.
  int get authoritativeNetCents =>
      frozenNetMinor ?? vatSplit(amountCents, vatPercent).netCents;

  /// Whether the line is work on a building abroad without VAT, which the VAT return states apart. The twin of `invoice_line_abroad`: a
  /// line with the seller's own VAT, or one whose treatment was set by hand to something else, stays in the boxes.
  bool get isWorkAbroad =>
      (vatCategory == uncl5305ReverseCharge || vatCategory == 'G') && (exactFacts?.placeCountry.isNotEmpty ?? false);

  /// Whether the line is a delivery charge that is part of the price of the goods beside it: its tax falls due with them and it is
  /// reported with them. It is no goods line all the same: it is never delivered or returned, and its revenue stays a service's.
  bool get chargeOfGoods => switch (switch (commercial) {
    final CommercialLineV1 v1 => v1.charge,
    final CommercialLineUnsupported u => u.raw['charge'],
    null => null,
  }) {
    final Map<Object?, Object?> charge => charge['with'] == 'goods',
    _ => false,
  };

  /// Whether the line sells goods; a line of a deposit is what the deposit is for. A charge that goes with goods is none.
  bool get sellsGoods => exactFacts?.supply == CommercialSupply.goods || deposit?.asksFor == 'goods';
}

/// What the lines of one invoice say together about their delivery charges.
extension InvoiceChargesOfGoods on Iterable<InvoiceLine> {
  /// Whether a charge among them can be part of the price of goods. It cannot where all the goods are materials of work on a
  /// building abroad: those are part of that work. A credit note of the charge alone has no goods lines and keeps what its line
  /// says. The server decides the same when it issues (`invoice_charges_settled`).
  bool get chargesFollowGoods {
    final goods = where((l) => switch (l.commercial) {
      final CommercialLineV1 v1 => v1.supply == CommercialSupply.goods,
      final CommercialLineUnsupported u => u.raw['supply'] == 'goods',
      null => false,
    });
    return goods.isEmpty || goods.any((l) => !l.isWorkAbroad);
  }
}

extension InvoiceLinePrinted on InvoiceLine {
  /// The quantity a document prints: the exact decimal with its unit, the
  /// legacy integer, or nothing for a line this reader cannot read.
  String get printedQuantity => switch (exactFacts) {
    final v1? => '${v1.quantity.text} ${v1.unit.label}',
    null => quantityText ?? '',
  };

  /// The entered unit price of a commercial line as text ('' when it cannot
  /// be read); null on a legacy line, whose price is derived as before.
  String? get printedUnitPrice => switch (commercial) {
    null => null,
    final CommercialLineV1 v1 => v1.unitPrice.amount.text,
    _ => '',
  };
}

extension InvoiceLinesCommercial on Iterable<InvoiceLine> {
  /// The lines this reader cannot interpret.
  List<InvoiceLine> get uninterpretable => [
    for (final l in this)
      if (l.unsupportedFacts != null) l,
  ];

  /// Whether the document can be issued, corrected, exported or stocked out
  /// by this reader: no line is a commercial line it cannot interpret.
  bool get commercialFactsReadable => uninterpretable.isEmpty;
}

/// A structured invoice of a document with commercial lines is refused: its
/// writers cannot state an exact quantity and unit yet (#4162 X1.B), and a
/// rounded or defaulted one would contradict the document.
class CommercialOutputBlocked implements Exception {
  const CommercialOutputBlocked();

  @override
  String toString() => 'CommercialOutputBlocked';
}
