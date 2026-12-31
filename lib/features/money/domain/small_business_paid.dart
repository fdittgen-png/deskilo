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
/// (`accountingView`, `accountingInstalments`). [givenUp] are the ids of the invoices whose rest nobody waits for, [dueBy]
/// says by which day the VAT return of the business takes an invoice.
typedef InvoicesWithMoney = ({
  Iterable<Invoice> invoices,
  Map<String, InvoiceMatch> matches,
  Map<String, List<TaxPointPayment>> instalments,
  Set<String> givenUp,
  VatTaxPointRule Function(Invoice) dueBy,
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
  final rule = countedOnOf(ask.country, asOf: asOf);
  if (rule.countedOn == CountedOn.issued) return turnover(soldByInvoice(books.invoices, dayOf));
  final paid = PaidInvoices.of(
    books,
    year: ask.year,
    currency: ask.currency,
    dayOf: dayOf,
    countedOn: rule.countedOn,
    countedBefore: countedOnOf(ask.country, asOf: '${ask.year - 1}-12-31').countedOn,
  );
  return turnover(paid.sold).countedWhenPaid(paid.open, rule);
}

/// What of the invoices came in, up to the end of one year.
@visibleForTesting
class PaidInvoices {
  const PaidInvoices._({required this.sold, required this.open});

  /// The parts paid, each on its day, whatever the year. What stands open in another currency is among them on its day of
  /// issue, because no sum takes it and it has to be named.
  final List<SoldDocument> sold;

  /// What the year leaves out: open at its end, paid while no payment says on which day, or fallen between two rules.
  final OpenInvoices open;

  /// Reads [books] for [year] of a business that keeps its books in [currency], on its days by [dayOf]. Where the day of the VAT
  /// counts, goods count on their delivery and an invoice due when it is issued on that day, as the return has them.
  /// [countedBefore] is the rule of the year before: what was delivered or paid under one by the day of issue can be in neither
  /// year.
  factory PaidInvoices.of(
    InvoicesWithMoney books, {
    required int year,
    required String currency,
    required DateTime Function(DateTime) dayOf,
    CountedOn countedOn = CountedOn.paid,
    CountedOn? countedBefore,
  }) {
    final reading = _Reading(
      books,
      year: year,
      currency: currency,
      dayOf: dayOf,
      countedOn: countedOn,
      turned: countedBefore == CountedOn.issued,
    );
    for (final i in books.invoices) {
      if (!i.isVoided && i.kind != InvoiceKind.settlement) reading.add(i);
    }
    List<NotCountedDocument> inOrder(List<_Named> named) =>
        [for (final n in named..sort((a, b) => a.at.compareTo(b.at))) n.document];
    return PaidInvoices._(
      sold: reading.sold,
      open: (
        unpaidMinor: reading.unpaidMinor,
        unpaidCount: reading.unpaidCount,
        undated: inOrder(reading.undated),
        betweenRules: inOrder(reading.betweenRules),
      ),
    );
  }
}

/// A document to be named, with the time that gives it its place in the list.
typedef _Named = ({DateTime at, NotCountedDocument document});

/// Reads the invoices of [books] one after the other and keeps what [PaidInvoices] says of them.
class _Reading {
  _Reading(this.books, {required this.year, required this.currency, required this.dayOf, required this.countedOn, required this.turned});

  final InvoicesWithMoney books;
  final int year;
  final String currency;
  final DateTime Function(DateTime) dayOf;
  final CountedOn countedOn;

  /// Whether [countedOn] is new in [year], and the year before counted by the day of issue.
  final bool turned;

  final sold = <SoldDocument>[];
  final undated = <_Named>[];

  /// What no year counts of each invoice, net.
  final _between = Map<Invoice, int>.identity();

  /// The invoices with something in [_between], each once with all that is missing of it.
  List<_Named> get betweenRules => [
    for (final MapEntry(key: i, value: net) in _between.entries)
      if (net != 0) (at: i.issuedAt, document: (number: i.number, currency: i.currency, amountMinor: net)),
  ];

  int unpaidMinor = 0;
  int unpaidCount = 0;

  /// Takes in [i]: what does not wait for the money on its own day, the rest by its payments.
  void add(Invoice i) {
    final issued = dayOf(i.issuedAt);
    final rest = countedOn == CountedOn.taxDue ? _withoutMoney(i, issued) : _RestOf(i, const []);
    if (rest == null) return;
    final money = _MoneyOf(i, rest, books.matches[i.id], books.instalments[i.id] ?? const []);
    for (final p in money.parts) {
      sold.add(money.part(from: p.from, to: p.to, at: p.at, day: dayOf(p.at)));
    }
    if (_losesBefore(i, issued)) _addBetween(i, _paidBefore(i, money).map((d) => d.goods + d.services));
    if (i.currency.toUpperCase() == currency.toUpperCase()) {
      if (issued.year <= year) _addOpen(i, money, issued);
    } else if (money.dated < money.size) {
      sold.add(money.part(from: money.dated, to: money.size, at: i.issuedAt, day: issued));
    }
  }

  /// Counts what of [i] has the day of its VAT without any money, as the return has it: goods on their delivery, and an
  /// invoice that is due when it is issued. What is left waits for the money; null when that is nothing.
  _RestOf? _withoutMoney(Invoice i, DateTime issued) {
    final goods = _deliveredOf(i, issued);
    for (final g in goods) {
      sold.add(_document(i, soldSplitOfLines([g.line]), at: g.on, day: g.on));
    }
    if (_losesBefore(i, issued)) {
      _addBetween(i, [
        for (final g in goods)
          if (g.on.year < year) g.line.authoritativeNetCents,
      ]);
    }
    if (goods.isNotEmpty && goods.length == i.lines.length) return null;
    final rest = _RestOf(i, [for (final g in goods) g.line]);
    if (books.dueBy(i) == VatTaxPointRule.receipt) return rest;
    sold.add(_document(i, rest.amounts, at: i.issuedAt, day: issued));
    return null;
  }

  /// Whether what was delivered or paid before [year] of [i], issued on [issued], is in no year: the old rule asked for the day
  /// of the invoice, which is of this year, and this one asks for a day before it.
  bool _losesBefore(Invoice i, DateTime issued) =>
      turned && issued.year == year && i.currency.toUpperCase() == currency.toUpperCase();

  /// Adds the [nets] to what is missing of [i].
  void _addBetween(Invoice i, Iterable<int> nets) => _between[i] = nets.fold(_between[i] ?? 0, (sum, net) => sum + net);

  /// The [money] of [i] that came in before [year], also where only the day of its confirmation is known.
  Iterable<SoldDocument> _paidBefore(Invoice i, _MoneyOf money) => [
    for (final p in money.parts)
      if (dayOf(p.at).year < year) money.part(from: p.from, to: p.to, at: p.at, day: dayOf(p.at)),
    if (money.undated > 0 && dayOf(money.latest!).year < year)
      money.part(from: money.dated, to: money.dated + money.undated, at: i.issuedAt, day: dayOf(money.latest!)),
  ];

  /// Says what of [i] came in on a day nobody recorded, and what is open at the end of the year.
  void _addOpen(Invoice i, _MoneyOf money, DateTime issued) {
    if (money.undated > 0 && dayOf(money.latest!).year >= year) {
      undated.add((
        at: i.issuedAt,
        document: (number: i.number, currency: i.currency, amountMinor: money.undatedRest),
      ));
    }
    // what counts as paid without a day is not waited for either
    final got = money.undated + money.parts.where((p) => dayOf(p.at).year <= year).fold<int>(0, (sum, p) => sum + p.to - p.from);
    if (got >= money.size || books.givenUp.contains(i.id)) return;
    final open = money.part(from: got, to: money.size, at: i.issuedAt, day: issued);
    unpaidMinor += open.goods + open.services;
    unpaidCount++;
  }
}

/// The lines of [invoice] whose VAT falls due with a delivery, each with its day, as the return takes them.
List<({InvoiceLine line, DateTime on})> _deliveredOf(Invoice invoice, DateTime issued) => [
  for (final g in invoice.goodsDays(issued))
    if (invoice.datesGoodsApart || g.line.sellsInsideUnion) g,
];

/// [amounts] of [invoice] as one document of the turnover.
SoldDocument _document(Invoice invoice, SoldAmounts amounts, {required DateTime at, required DateTime day}) => (
  at: at,
  day: day,
  till: false,
  kind: 'invoice',
  number: invoice.number,
  currency: invoice.currency,
  goods: amounts.goods,
  services: amounts.services,
  unsaid: amounts.unsaid,
);

/// What of an invoice waits for its money: all of it but the lines [delivered].
class _RestOf {
  _RestOf(Invoice invoice, List<InvoiceLine> delivered) {
    final all = soldSplitOf(invoice);
    final gone = soldSplitOfLines(delivered);
    amounts = (goods: all.goods - gone.goods, services: all.services - gone.services, unsaid: all.unsaid - gone.unsaid);
    final total = invoice.lines.isEmpty ? invoice.totalCents : invoice.lines.fold(0, (sum, l) => sum + l.amountCents);
    size = total.abs();
    cents = total - delivered.fold(0, (sum, l) => sum + l.amountCents);
  }

  late final SoldAmounts amounts;

  /// The sum of the whole invoice without its sign: what the money is measured against, also where goods left it, because
  /// half of the money pays half of the services.
  late final int size;

  /// What the invoice asks for the rest, with its sign.
  late final int cents;
}

/// The money of one invoice, measured on the sum of its lines: never more than that.
class _MoneyOf {
  _MoneyOf(this.invoice, this.rest, InvoiceMatch? match, List<TaxPointPayment> instalments) {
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

  /// What the money pays, beside goods that counted on their delivery.
  final _RestOf rest;

  int get size => rest.size;

  /// The payments, each from what was reached before it to what is reached with it.
  final List<({DateTime at, int from, int to})> parts = [];

  /// How much came in on a known day.
  int dated = 0;

  /// How much is confirmed as paid while no payment says when, and the last day it can have come.
  int undated = 0;
  DateTime? latest;

  /// What [undated] pays of the rest, below zero for a credit note.
  int get undatedRest => (rest.cents * undated / size).round();

  /// What the money between [from] and [to] pays of the invoice. Each amount is what is reached at the end less what was
  /// reached before, so the parts add up to the invoice to the cent.
  SoldDocument part({required int from, required int to, required DateTime at, required DateTime day}) {
    int share(int whole) => size == 0 ? whole : (whole * to / size).round() - (whole * from / size).round();
    final goods = share(rest.amounts.goods);
    return _document(
      invoice,
      (goods: goods, services: share(rest.amounts.goods + rest.amounts.services) - goods, unsaid: share(rest.amounts.unsaid)),
      at: at,
      day: day,
    );
  }
}
