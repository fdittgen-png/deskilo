// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4658 -- a VAT rate switched off stays readable, because the documents that charged it still name it; it is never
// offered, counted or taken for "this business has a rate" again. One place says which rates are in force.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;

/// The rates a business charges today, out of every rate it ever kept.
extension VatRatesInForce on Iterable<VatRate> {
  /// The rates switched on, in their order.
  List<VatRate> get inForce => [
    for (final r in this)
      if (r.active) r,
  ];

  /// The rates switched on, and those [kept] names: a line that already charges a switched-off rate keeps it.
  List<VatRate> inForceOr(Iterable<String?> kept) {
    final names = kept.whereType<String>().toSet();
    return [
      for (final r in this)
        if (r.active || names.contains(r.id)) r,
    ];
  }
}
