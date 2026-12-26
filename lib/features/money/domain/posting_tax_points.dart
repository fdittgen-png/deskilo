// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The output tax of a sale in the books: which part of it is due on the day of
// issue, which part waits on `vat_pending` for its tax point, and the entries
// that release it. The tax of goods that fall due with their delivery and that
// of services wait each on their own, as `posting_sale_by_tax_point` books them
// on the server.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'posting_book.dart';
import 'posting_goods.dart';
import 'release_numbers.dart';

/// [minor] in the currency of [i].
AccountingAmount amountIn(Invoice i, int minor) => AccountingAmount(i.currency, minor);

/// One rate group of a document: its gross, net and tax, the goods in them,
/// and the group that qualifies its roles (null: the bases, for an untaxed
/// document), with the total its lines are found by.
typedef SalePart = ({int gross, int net, int vat, GoodsPart goods, String? group, InvoiceVatTotal? total});

/// The parts of [i]: one per VAT total, or one untaxed part of its amount.
List<SalePart> salePartsOf(Invoice i, String Function(InvoiceVatTotal) groupOf) =>
    i.vatTotals.isNotEmpty
    ? [
        for (final t in i.vatTotals)
          (
            gross: t.netCents + t.vatCents,
            net: t.netCents,
            vat: t.vatCents,
            goods: goodsPartOf(i, t),
            group: groupOf(t),
            total: t,
          ),
      ]
    : [(gross: i.totalCents, net: i.totalCents, vat: 0, goods: goodsPartOf(i), group: null, total: null)];

/// The credit side of part [p]: its services, then its goods where the book
/// has an account for them. Each tax line follows its own base, which is how
/// the exports read a line with its tax; where the tax of goods and that of
/// services wait apart ([waiting]), the tax due at once and the tax that waits
/// follow both bases.
List<PostingLine> saleLines(Invoice i, SalePart p, PostingBook book, DateTime day, {required TaxWaiting waiting}) {
  final role = book.goodsRole(BookRole.revenueGoods, BookRole.revenue, day, qualifier: p.group);
  final goods = role == BookRole.revenueGoods ? p.goods : noGoods;
  final apart = waiting.split && waiting.goods != waiting.rest;
  return [
    for (final (role, net, vat) in [
      (BookRole.revenue, p.net - goods.net, p.vat - goods.vat),
      (BookRole.revenueGoods, goods.net, goods.vat),
    ]) ...[
      // A kind with nothing to book needs no account.
      if (net != 0)
        ?postingLine(
          role,
          book.code(role, day, qualifier: p.group),
          amountIn(i, net),
          debitSide: false,
          qualifier: p.group,
        ),
      if (vat != 0 && !apart) ?_outputTax(i, vat, p.group, book, day, deferred: waiting.rest),
    ],
    if (p.total case final total? when apart)
      for (final (:cents, :waits) in taxByWaiting(i, waiting, percent: total.percent, category: total.category, vatCents: p.vat))
        ?_outputTax(i, cents, p.group, book, day, deferred: waits),
  ];
}

/// The output tax [vat] of the rate group [group]: due now on `vat_output:<group>`, or waiting
/// on `vat_pending` for its tax point.
PostingLine? _outputTax(
  Invoice i,
  int vat,
  String? group,
  PostingBook book,
  DateTime day, {
  required bool deferred,
}) => deferred
    ? postingLine(
        BookRole.vatPending,
        book.code(BookRole.vatPending, day),
        amountIn(i, vat),
        debitSide: false,
      )
    : postingLine(
        BookRole.vatOutput,
        book.code(BookRole.vatOutput, day, qualifier: group),
        amountIn(i, vat),
        debitSide: false,
        qualifier: group,
      );

/// Which part of [i]'s output tax is not exactly due on its issue day.
TaxWaiting waitingTaxOf(Invoice i, VatTaxPointIndex? taxPoints) {
  final vat = i.vatTotals.fold<int>(0, (s, t) => s + t.vatCents);
  final issued = DateTime(i.issuedAt.year, i.issuedAt.month, i.issuedAt.day);
  return taxPoints?.waitingOf(i.id, issued, vat) ?? noTaxWaits;
}

/// The tax of the part [p] of [i] that still waits on `vat_pending` when the
/// rest of the invoice is written off with the tax [tax]. Without goods apart
/// that is the written-off tax itself; else it is what no payment released,
/// and the tax of goods that fell due leaves `vat_output` instead.
int stillWaiting(Invoice i, SalePart p, int tax, TaxWaiting waiting, VatTaxPointIndex? taxPoints) {
  final total = p.total;
  if (!waiting.rest || total == null) return 0;
  if (!waiting.split) return tax;
  final released = (taxPoints?.amountsOf(i.id) ?? const [])
      .where((a) => !a.atDelivery && a.percent == total.percent)
      .fold(0, (s, a) => s + a.vatCents);
  return p.vat - i.deliveryVatOf(total.percent, total.category) - released;
}

/// The tax of [i] released on each tax point, one entry per day and rate
/// group (as `compute_postings` groups them), with the number of the payment
/// in [m] it follows. Only the part that waits ([waiting]) is released.
List<Posting> releasedTax(
  Invoice i,
  InvoiceMatch? m,
  VatTaxPointIndex taxPoints,
  PostingBook book,
  String Function(InvoiceVatTotal) groupOf, {
  required TaxWaiting waiting,
}) {
  final byDay = <DateTime, Map<String?, int>>{};
  for (final a in taxPoints.amountsOf(i.id)) {
    if (!(a.atDelivery ? waiting.goods : waiting.rest)) continue;
    final group = groupOf(
      InvoiceVatTotal(
        percent: a.percent,
        category: 'S',
        grossCents: a.grossCents,
        netCents: a.netCents,
        vatCents: a.vatCents,
      ),
    );
    final day = byDay.putIfAbsent(a.on, () => {});
    final key = group.isEmpty ? null : group;
    day[key] = (day[key] ?? 0) + a.vatCents;
  }
  final days = byDay.keys.toList()..sort();
  final numbers = releaseNumbers(i, m, days);
  return [
    for (final on in days)
      for (final MapEntry(key: group, value: vat) in byDay[on]!.entries)
        if (vat != 0)
          Posting(
            journal: PostingJournal.other,
            date: on,
            kind: PostingKind.vatRelease,
            part: numbers[on]!,
            documentId: i.id,
            documentNumber: i.number,
            lines: [
              ?postingLine(
                BookRole.vatPending,
                book.code(BookRole.vatPending, on),
                amountIn(i, vat),
                debitSide: true,
              ),
              ?postingLine(
                BookRole.vatOutput,
                book.code(BookRole.vatOutput, on, qualifier: group),
                amountIn(i, vat),
                debitSide: false,
                qualifier: group,
              ),
            ],
          ),
  ];
}
