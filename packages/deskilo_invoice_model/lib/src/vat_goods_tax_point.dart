// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The goods of an invoice whose tax falls due with their delivery, apart from its services, whose tax waits for the
// money. The twin of `invoice_line_due_at_delivery`, `vat_goods_due`, `posting_delivery_vat` and
// `vat_goods_tax_point` on the server. The return, the books, the exports and the printed sentence all ask here, so they
// cannot part.
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';

import 'commercial_deposit.dart';
import 'commercial_line_snapshot.dart';
import 'invoice.dart';
import 'goods_free_of_vat.dart';
import 'invoice_line_commercial.dart';

/// The key of the legal snapshot that says when the tax on goods falls due, and its one value.
const goodsExigibilityKey = 'vat_exigibility_goods';
const goodsAtDelivery = 'delivery';

/// When the tax on goods sold in [country] falls due by the policy in force on [asOf]: [goodsAtDelivery], or null where
/// goods and services have one rule. Name the day, or hand in the reference of a day (`TaxReferenceSet.on`): without either
/// the reference answers with the last confirmed version, and the server goes by the day alone.
String? vatGoodsTaxPoint(String country, {String? asOf, required TaxReferenceSet reference}) {
  final row = reference.resolved(asOf).lookup(TaxDomain.taxPoint, country, 'policy');
  final goods = (row?.value as TaxPointValue?)?.goods ?? '';
  return goods.isEmpty ? null : goods;
}

/// What an invoice of a seller in [country] freezes under [goodsExigibilityKey], given its `vat_exigibility`
/// [exigibility]. Goods fall due apart only where services wait for the money: a seller who chose invoices has one day
/// for both, and the answer is null.
String? goodsExigibilityOf(String exigibility, String country, {String? asOf, required TaxReferenceSet reference}) =>
    exigibility == 'payment' ? vatGoodsTaxPoint(country, asOf: asOf, reference: reference) : null;

/// The goods of one day and rate of an invoice.
typedef GoodsDue = ({DateTime on, double percent, String kind, int grossCents, int netCents});

/// How a line stands to the day of its goods.
extension InvoiceLineGoodsTaxPoint on InvoiceLine {
  /// Whether the line falls due with the delivery of goods. A deposit that is asked is due when it is paid, whatever it
  /// is for; one that is taken off again follows what it was for. A delivery charge that belongs to the goods follows them.
  bool get dueAtDelivery => switch (deposit?.role) {
    DepositRole.asked => false,
    DepositRole.deducted || DepositRole.rateOff || DepositRole.ratePaid => deposit!.asksFor == 'goods',
    null => chargeOfGoods || switch (commercial) {
      final CommercialLineV1 v1 => v1.supply == CommercialSupply.goods,
      final CommercialLineUnsupported u => u.raw['supply'] == 'goods',
      null => false,
    },
  };

  /// The day the line froze for its goods; null where it says none, on a line of a deposit, which copies the day of
  /// the deposit and not that of the goods, and on a charge, which has the day of its invoice.
  DateTime? get _deliveryDay {
    if (goodsFreeOfVat?.day case final day?) return day;
    if (deposit?.role != null || chargeOfGoods) return null;
    final facts = switch (commercial) {
      final CommercialLineV1 v1 => v1.taxFacts,
      final CommercialLineUnsupported u => u.raw['tax_facts'],
      null => null,
    };
    final day = facts is Map ? DateTime.tryParse('${facts['tax_point'] ?? ''}') : null;
    return day == null ? null : DateTime(day.year, day.month, day.day);
  }
}

/// What an invoice says about the day of its goods.
extension InvoiceGoodsTaxPoint on Invoice {
  /// Whether the invoice froze a day of their own for its goods. One without the key keeps the rule it printed.
  bool get datesGoodsApart => legalSnapshot?[goodsExigibilityKey] == goodsAtDelivery;

  /// The goods of the invoice per day and rate, by day and then the higher rate first; none where it has one rule for
  /// everything. A line without a day takes the last day of the goods beside it, and [issued] stands in when no goods
  /// have one. A credit note is due when it is issued. With [kindOf] the goods of a day and rate are told apart by what it says.
  List<GoodsDue> goodsDue(DateTime issued, {String Function(InvoiceLine line)? kindOf}) {
    final due = <(DateTime, double, String), GoodsDue>{};
    for (final (:line, :on) in goodsDays(issued)) {
      // goods sold inside the Union have the day their line froze under every rule
      if (!datesGoodsApart && !line.sellsInsideUnion) continue;
      final kind = kindOf?.call(line) ?? '';
      final before = due[(on, line.vatPercent, kind)];
      due[(on, line.vatPercent, kind)] = (
        on: on,
        percent: line.vatPercent,
        kind: kind,
        grossCents: (before?.grossCents ?? 0) + line.amountCents,
        netCents: (before?.netCents ?? 0) + line.authoritativeNetCents,
      );
    }
    return due.values.toList()..sort((a, b) {
      final byDay = a.on.compareTo(b.on);
      if (byDay != 0) return byDay;
      final byRate = b.percent.compareTo(a.percent);
      return byRate != 0 ? byRate : a.kind.compareTo(b.kind);
    });
  }

  /// Each line that is reported as goods, with the day of its goods, also where the invoice froze one rule for everything:
  /// a report of deliveries asks for that day whenever the tax falls due. The days are found as [goodsDue] says.
  List<({InvoiceLine line, DateTime on})> goodsDays(DateTime issued) {
    // materials of work abroad are part of that work, so they are dated with it
    final goods = _dueWithGoods.where((l) => !l.isWorkAbroad).toList();
    DateTime? last;
    // the day of goods sold inside the Union is theirs alone
    for (final line in goods.where((l) => !l.sellsInsideUnion)) {
      final day = line._deliveryDay;
      if (day != null && (last == null || day.isAfter(last))) last = day;
    }
    final credit = totalCents < 0 || creditOfInvoiceId != null;
    return [for (final line in goods) (line: line, on: credit ? issued : line._deliveryDay ?? last ?? issued)];
  }

  /// The lines that fall due with the delivery of goods; a charge only where the invoice has goods it can go with.
  Iterable<InvoiceLine> get _dueWithGoods {
    final charges = lines.chargesFollowGoods;
    return lines.where((l) => l.dueAtDelivery && (charges || !l.chargeOfGoods));
  }

  /// The tax of the goods at [percent] and [category] that falls due with their delivery: the part of a VAT total that
  /// does not wait for the money. Asked only where the invoice dates its goods apart.
  int deliveryVatOf(double percent, String category) => _dueWithGoods
      .where((l) => l.vatPercent == percent && _sold(l.vatCategory) == _sold(category))
      .fold(0, (s, l) => s + l.amountCents - l.authoritativeNetCents);

  /// The taxable amount [deliveryVatOf] is the tax on.
  int deliveryNetOf(double percent, String category) => _dueWithGoods
      .where((l) => l.vatPercent == percent && _sold(l.vatCategory) == _sold(category))
      .fold(0, (s, l) => s + l.authoritativeNetCents);
}

/// The category of a sale; one issued before categories were frozen is a standard sale.
String _sold(String category) => category.isEmpty ? 'S' : category;
