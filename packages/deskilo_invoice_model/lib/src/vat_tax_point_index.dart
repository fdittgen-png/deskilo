// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The dated tax of every invoice, looked up by invoice, and which part of it
// waits on the pending account of the books.
import 'invoice.dart';
import 'vat_goods_tax_point.dart';
import 'vat_tax_point.dart';

/// Which part of an invoice's output tax waits on the pending account for its
/// tax point: that of the [goods], that of the [rest]. [split] says that the
/// goods are dated apart at all; without it the [rest] is the whole invoice.
typedef TaxWaiting = ({bool split, bool goods, bool rest});

/// Nothing waits: the whole tax is due on the day of issue.
const TaxWaiting noTaxWaits = (split: false, goods: false, rest: false);

/// The output tax [vatCents] of [invoice] at [percent] and [category], cut
/// into what is due at once and what [waiting] leaves on the pending account,
/// in this order. Only where one part waits and the other does not are there
/// two. The twin of `posting_sale_by_tax_point`.
List<({int cents, bool waits})> taxByWaiting(
  Invoice invoice,
  TaxWaiting waiting, {
  required double percent,
  required String category,
  required int vatCents,
}) {
  if (!waiting.split || waiting.goods == waiting.rest) return [(cents: vatCents, waits: waiting.rest)];
  final goods = invoice.deliveryVatOf(percent, category);
  final waits = waiting.goods ? goods : vatCents - goods;
  return [
    if (vatCents != waits) (cents: vatCents - waits, waits: false),
    if (waits != 0) (cents: waits, waits: true),
  ];
}

/// The ledger by invoice, as the exports read it (#2355): the FEC moves
/// VAT to the collected account per tax point day, DATEV dates each part
/// of a sale in field 116.
class VatTaxPointIndex {
  VatTaxPointIndex(Iterable<VatTaxPointAmount> amounts) {
    for (final a in amounts) {
      _byInvoice.putIfAbsent(a.invoiceId, () => []).add(a);
    }
  }

  final _byInvoice = <String, List<VatTaxPointAmount>>{};

  /// #2365 — every dated amount of [invoiceId].
  List<VatTaxPointAmount> amountsOf(String invoiceId) =>
      _byInvoice[invoiceId] ?? const [];

  /// [invoiceId]'s amounts summed per tax point day by [of], in date
  /// order, only those [where] names; empty when nothing of it is due yet.
  Map<DateTime, int> byDay(
    String invoiceId,
    int Function(VatTaxPointAmount amount) of, {
    bool Function(VatTaxPointAmount amount)? where,
  }) {
    final days = <DateTime, int>{};
    for (final a in _byInvoice[invoiceId] ?? const <VatTaxPointAmount>[]) {
      if (where != null && !where(a)) continue;
      days[a.on] = (days[a.on] ?? 0) + of(a);
    }
    final ordered = days.keys.toList()..sort();
    return {for (final day in ordered) day: days[day]!};
  }

  /// Which part of the [booked] VAT of [invoiceId] is NOT exactly due on
  /// [issued], and so waits on a pending account until its tax points. The
  /// index must hold the parts ([vatTaxPointParts]) to tell goods apart.
  TaxWaiting waitingOf(String invoiceId, DateTime issued, int booked) {
    if (booked == 0) return noTaxWaits;
    final amounts = amountsOf(invoiceId);
    bool away(bool goods) => amounts.any((a) => a.atDelivery == goods && a.vatCents != 0 && a.on != issued);
    int vat(bool Function(VatTaxPointAmount a) which) => amounts.where(which).fold(0, (s, a) => s + a.vatCents);
    return (
      split: amounts.any((a) => a.atDelivery),
      goods: away(true),
      rest: away(false) || vat((a) => !a.atDelivery && a.on == issued) != booked - vat((a) => a.atDelivery),
    );
  }
}
