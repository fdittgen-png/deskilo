// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The invoices of a small business where the law counts money received: each part on the day it came in. The twin of the
// server's invoice_money_in and small_business_sold_when_paid; the days and the shares are those of the VAT return on receipts.
import 'dart:math' show max, min;

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:meta/meta.dart';

import 'small_business_threshold.dart';
import 'small_business_turnover.dart';

export 'small_business_turnover.dart';

/// The invoices of a business with what came in for them, a grouping resolved into the invoices it asks for
/// (`accountingView`, `accountingInstalments`). [givenUp] are the ids of the invoices whose rest nobody waits for.
typedef InvoicesWithMoney = ({
  Iterable<Invoice> invoices,
  Map<String, InvoiceMatch> matches,
  Map<String, List<TaxPointPayment>> instalments,
  Set<String> givenUp,
});

/// The ids of the [invoices] whose rest was given up, those of a grouping given up among them; [matches] as they are kept.
Set<String> invoicesGivenUp(Iterable<Invoice> invoices, Map<String, InvoiceMatch> matches) => {
  for (final i in invoices)
    if (matches[i.id]?.writeoffAt != null) ...[i.id, if (!i.isVoided) for (final s in i.settles) s.invoiceId],
};

/// The turnover [ask] is about, from the [books] and what the [till] sold, on the days by [dayOf]: the invoices on the day the
/// country of the business names in the limits in force on [asOf]. [told] are the keys somebody has confirmed.
SmallBusinessTurnover smallBusinessTurnoverOfBooks({
  required SmallBusinessAsk ask,
  required InvoicesWithMoney books,
  required Iterable<SoldDocument> till,
  required String asOf,
  required DateTime Function(DateTime) dayOf,
  Set<String> told = const {},
}) {
  SmallBusinessTurnover turnover(Iterable<SoldDocument> invoices) =>
      smallBusinessTurnoverOf(ask: ask, sold: [...invoices, ...till], asOf: asOf, told: told);
  if (countedOnOf(ask.country, asOf: asOf) == CountedOn.issued) return turnover(soldByInvoice(books.invoices, dayOf));
  final paid = PaidInvoices.of(books, year: ask.year, currency: ask.currency, dayOf: dayOf);
  return turnover(paid.sold).countedWhenPaid(paid.open);
}

/// What of the invoices came in, up to the end of one year.
@visibleForTesting
class PaidInvoices {
  const PaidInvoices._({required this.sold, required this.open});

  /// The parts paid, each on its day, whatever the year. What stands open in another currency is among them on its day of
  /// issue, because no sum takes it and it has to be named.
  final List<SoldDocument> sold;

  /// What the year leaves out: open at its end, or paid while no payment says on which day.
  final OpenInvoices open;

  /// Reads [books] for [year] of a business that keeps its books in [currency], on its days by [dayOf].
  factory PaidInvoices.of(
    InvoicesWithMoney books, {
    required int year,
    required String currency,
    required DateTime Function(DateTime) dayOf,
  }) {
    final sold = <SoldDocument>[];
    final undated = <({DateTime at, NotCountedDocument document})>[];
    var unpaid = 0;
    var count = 0;
    for (final i in books.invoices) {
      if (i.isVoided || i.kind == InvoiceKind.settlement) continue;
      final money = _MoneyOf(i, books.matches[i.id], books.instalments[i.id] ?? const []);
      final own = i.currency.toUpperCase() == currency.toUpperCase();
      final issued = dayOf(i.issuedAt);
      for (final p in money.parts) {
        sold.add(money.part(from: p.from, to: p.to, at: p.at, day: dayOf(p.at)));
      }
      if (!own) {
        if (money.dated < money.size) sold.add(money.part(from: money.dated, to: money.size, at: i.issuedAt, day: issued));
        continue;
      }
      if (issued.year > year) continue;
      if (money.undated > 0 && dayOf(money.latest!).year >= year) {
        undated.add((
          at: i.issuedAt,
          document: (number: i.number, currency: i.currency, amountMinor: i.totalCents < 0 ? -money.undated : money.undated),
        ));
      }
      // what counts as paid without a day is not waited for either
      final got = min<int>(
        money.size,
        money.undated + money.parts.where((p) => dayOf(p.at).year <= year).fold(0, (sum, p) => sum + p.to - p.from),
      );
      if (got >= money.size || books.givenUp.contains(i.id)) continue;
      final rest = money.part(from: got, to: money.size, at: i.issuedAt, day: issued);
      unpaid += rest.goods + rest.services;
      count++;
    }
    undated.sort((a, b) => a.at.compareTo(b.at));
    return PaidInvoices._(
      sold: sold,
      open: (unpaidMinor: unpaid, unpaidCount: count, undated: [for (final u in undated) u.document]),
    );
  }
}

/// The money of one invoice, measured on the sum of its lines: never more than that.
class _MoneyOf {
  _MoneyOf(this.invoice, InvoiceMatch? match, List<TaxPointPayment> instalments) {
    final came = paymentsOf(match, instalments).where((p) => p.cents > 0).toList()..sort((a, b) => a.on.compareTo(b.on));
    if (size == 0) {
      // settled by itself on the day it was issued
      parts.add((at: invoice.issuedAt, from: 0, to: 0));
      return;
    }
    var reached = 0;
    for (final p in came) {
      final to = min(size, reached + p.cents);
      if (to > reached) parts.add((at: p.on, from: reached, to: to));
      reached = to;
    }
    dated = reached;
    if (match == null || match.pending) return;
    undated = max(0, min(size, match.paidCents) - came.fold(0, (sum, p) => sum + p.cents));
    latest = match.matchedAt;
  }

  final Invoice invoice;

  /// What the money is measured against.
  late final int size = (invoice.lines.isEmpty ? invoice.totalCents : invoice.lines.fold(0, (sum, l) => sum + l.amountCents)).abs();
  late final _split = soldSplitOf(invoice);

  /// The payments, each from what was reached before it to what is reached with it.
  final List<({DateTime at, int from, int to})> parts = [];

  /// How much came in on a known day.
  int dated = 0;

  /// How much is confirmed as paid while no payment says when, and the last day it can have come.
  int undated = 0;
  DateTime? latest;

  /// What the money between [from] and [to] pays of the invoice. Each amount is what is reached at the end less what was
  /// reached before, so the parts add up to the invoice to the cent.
  SoldDocument part({required int from, required int to, required DateTime at, required DateTime day}) {
    int share(int whole) => size == 0 ? whole : (whole * to / size).round() - (whole * from / size).round();
    final goods = share(_split.goods);
    return (
      at: at,
      day: day,
      till: false,
      kind: 'invoice',
      number: invoice.number,
      currency: invoice.currency,
      goods: goods,
      services: share(_split.goods + _split.services) - goods,
      unsaid: share(_split.unsaid),
    );
  }
}
