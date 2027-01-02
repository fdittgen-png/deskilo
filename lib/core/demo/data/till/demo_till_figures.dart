// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the Demo's till is to the return, the books, the French sales report and the figures: one reading of its receipts and
// closed days, by the server's rules, so the four cannot say different sums.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatTaxPointAmount, vatTillDocument;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../book_profile_repository.dart' show demoDayOf;
import '../demo_till_drawer.dart';
import 'demo_drawer_day.dart' show DemoCardDay;
import 'demo_till_domain.dart';
import 'demo_till_rules.dart' show demoTillTax;
import 'demo_till_setup.dart';
import 'demo_till_store.dart';

/// The lines of one receipt at one rate, goods or services.
typedef _Sold = ({DateTime day, num percent, bool goods, int gross, int tax});

/// How the books name an account: the code of a role on a day, and which of two roles a sale of goods goes to.
typedef DemoTillAccounts = ({
  String? Function(BookRole role, DateTime day, {String? qualifier}) code,
  BookRole Function(BookRole goods, BookRole otherwise, DateTime day, {String? qualifier}) goodsRole,
});

/// Card sales of one day and till a movement of the bank paid, as the books read them: [cents] below zero takes an earlier
/// one back, both on the day the money arrived.
typedef DemoCardsPaid = ({
  String id,
  String? tillId,
  DateTime day,
  String kind,
  int cents,
  DateTime receivedOn,
  String reference,
});

/// The till beside the invoices, as the figures take it.
typedef DemoTillKpi = ({int salesMinor, int correctionsMinor, int sales, int receivedMinor});

/// The figures of one business's till.
class DemoTillFigures {
  const DemoTillFigures(this._t, this._s, this._drawer);

  final DemoTillSetup _t;
  final DemoTillStore _s;
  final DemoTillDrawer? _drawer;

  /// The finished sales and corrections, the oldest first.
  List<DemoTillReceipt> get _finished => [
    for (final r in _s.book.values)
      if (r.state == 'finalized' && r.finalizedAt != null && (r.kind == 'sale' || r.kind == 'correction')) r,
  ]..sort((a, b) => a.finalizedAt!.compareTo(b.finalizedAt!));

  DateTime _dayOf(DemoTillReceipt r) => demoDayOf(r.finalizedAt!);

  /// What [r] sold by rate and kind; a correction counts below zero. The tax of a rate is worked out once on its whole, and
  /// the goods take what the services leave of it.
  List<_Sold> _soldOn(DemoTillReceipt r) {
    final sign = r.kind == 'sale' ? 1 : -1;
    final byRate = <num, ({int goods, int services})>{};
    for (final l in r.lines) {
      final rate = _s.lineRates[l.id] ?? _t.vatPercent;
      final seen = byRate[rate] ?? (goods: 0, services: 0);
      byRate[rate] = (
        goods: seen.goods + (l.goods ? l.grossMinor : 0),
        services: seen.services + (l.goods ? 0 : l.grossMinor),
      );
    }
    return [
      for (final MapEntry(key: rate, value: sum) in byRate.entries)
        for (final (goods, gross, tax) in [
          (false, sum.services, demoTillTax(sum.services, rate)),
          (true, sum.goods, demoTillTax(sum.goods + sum.services, rate) - demoTillTax(sum.services, rate)),
        ])
          if (gross != 0) (day: _dayOf(r), percent: rate, goods: goods, gross: sign * gross, tax: sign * tax),
    ];
  }

  /// Every finished sale and correction, net and below zero for a correction, as the limit for small businesses takes them.
  List<({DateTime at, DateTime day, bool sale, String number, String currency, int goods, int services})> get soldNet {
    int net(DemoTillReceipt r, {required bool goods}) =>
        _soldOn(r).where((s) => s.goods == goods).fold(0, (a, s) => a + s.gross - s.tax);
    return [
      for (final r in _finished)
        (
          at: r.finalizedAt!,
          day: _dayOf(r),
          sale: r.kind == 'sale',
          number: r.number,
          currency: _t.currency,
          goods: net(r, goods: true),
          services: net(r, goods: false),
        ),
    ];
  }

  /// One amount for each day and rate, as the return takes them; the id names the day and never a receipt.
  List<VatTaxPointAmount> get taxPoints {
    final sums = <(DateTime, num), ({int gross, int tax})>{};
    for (final s in _finished.expand(_soldOn)) {
      final seen = sums[(s.day, s.percent)] ?? (gross: 0, tax: 0);
      sums[(s.day, s.percent)] = (gross: seen.gross + s.gross, tax: seen.tax + s.tax);
    }
    return [
      for (final MapEntry(key: (day, percent), value: sum) in sums.entries)
        VatTaxPointAmount(
          invoiceId: '$vatTillDocument${day.year}-${day.month}-${day.day}',
          on: day,
          percent: percent.toDouble(),
          grossCents: sum.gross,
          netCents: sum.gross - sum.tax,
          vatCents: sum.tax,
        ),
    ];
  }

  /// The till beside the invoices in the months [from] to [to] (`YYYY-MM`); null where the business never sold at one.
  DemoTillKpi? kpi(String from, String to) {
    final all = _finished;
    if (all.isEmpty) return null;
    bool asked(String month) => month.compareTo(from) >= 0 && month.compareTo(to) <= 0;
    final months = [for (final r in all) if (asked(yearMonth(_dayOf(r).year, _dayOf(r).month))) r];
    final sales = months.where((r) => r.kind == 'sale');
    final corrections = months.where((r) => r.kind == 'correction').toList();
    final corrected = corrections.fold(0, (a, r) => a + r.totals.grossMinor);
    return (
      salesMinor: sales.fold(0, (a, r) => a + r.totals.grossMinor) - corrected,
      correctionsMinor: corrected,
      sales: sales.length,
      receivedMinor:
          sales.expand((r) => r.tenders).where((t) => t.state == 'accepted').fold(0, (a, t) => a + t.amountMinor) -
          corrections.fold(0, (a, r) => a + r.refunded),
    );
  }

  /// What the till sold in the months [from] to [to] (`YYYY-MM`), net and less its corrections; null where the business
  /// never sold at one. The receipts are those of [soldNet], so the costs and the limit cannot say different sums.
  int? netOf(String from, String to) {
    final all = soldNet;
    if (!all.any((r) => r.sale)) return null;
    bool asked(String month) => month.compareTo(from) >= 0 && month.compareTo(to) <= 0;
    return all
        .where((r) => asked(yearMonth(r.day.year, r.day.month)))
        .fold<int>(0, (a, r) => a + r.goods + r.services);
  }

  /// Whether the books hold [receipt]: its day is closed.
  bool inBooks(CounterBookReceipt receipt) =>
      _closed(receipt.number, demoDayOf(receipt.finalizedAt!), sale: receipt.isSale);

  bool _closed(String number, DateTime day, {required bool sale}) {
    final drawer = _drawer;
    if (drawer == null) return false;
    if (sale) return drawer.closedReceipts.contains(number);
    return drawer.closedDays.any((d) => DateTime.parse(d.businessDate) == day);
  }

  /// What the returns hold of the till from [from] to [to].
  TillInReturns inReturns(DateTime from, DateTime to) {
    final all = [
      for (final r in _finished)
        if (!_dayOf(r).isBefore(from) && !_dayOf(r).isAfter(to)) r,
    ];
    final sales = all.where((r) => r.kind == 'sale').toList();
    final corrections = all.where((r) => r.kind == 'correction').toList();
    final open = <(DateTime, String), int>{};
    for (final r in sales) {
      if (_closed(r.number, _dayOf(r), sale: true)) continue;
      final till = _drawer?.nameOfTill(r.tillId) ?? '';
      open[(_dayOf(r), till)] = (open[(_dayOf(r), till)] ?? 0) + r.totals.grossMinor;
    }
    final days = <(DateTime, bool, num), ({int net, int tax, int receipts})>{};
    final money = <(DateTime, num), ({int gross, int tax})>{};
    for (final r in all) {
      for (final s in _soldOn(r)) {
        final seen = days[(s.day, s.goods, s.percent)] ?? (net: 0, tax: 0, receipts: 0);
        days[(s.day, s.goods, s.percent)] = (
          net: seen.net + s.gross - s.tax,
          tax: seen.tax + s.tax,
          receipts: seen.receipts + (r.kind == 'sale' ? 1 : 0),
        );
        // a correction gives money back only once it is paid out
        if (s.goods || (r.kind == 'correction' && r.refunded == 0)) continue;
        final paid = money[(s.day, s.percent)] ?? (gross: 0, tax: 0);
        money[(s.day, s.percent)] = (gross: paid.gross + s.gross, tax: paid.tax + s.tax);
      }
    }
    return TillInReturns(
      currency: _t.currency,
      sales: sales.length,
      salesMinor: sales.fold(0, (a, r) => a + r.totals.grossMinor),
      corrections: corrections.length,
      correctionsMinor: corrections.fold(0, (a, r) => a + r.totals.grossMinor),
      notClosed: [
        for (final MapEntry(key: (day, till), value: sum) in open.entries) (day: day, till: till, totalMinor: sum),
      ],
      days: [
        for (final MapEntry(key: (day, goods, percent), value: sum) in days.entries)
          (
            day: day,
            goods: goods,
            percent: percent.toDouble(),
            netCents: sum.net,
            taxCents: sum.tax,
            receipts: sum.receipts,
          ),
      ],
      money: [
        for (final MapEntry(key: (day, percent), value: sum) in money.entries)
          (day: day, percent: percent.toDouble(), grossCents: sum.gross, taxCents: sum.tax),
      ],
    );
  }

  /// The till from [from] to [to] day by day, by the server's rule: one entry for each closed day of a till, for each day of
  /// a till nobody closed and for each correction, with its rates.
  TillVatDays vatDays(DateTime from, DateTime to) {
    final numbers = {for (final r in _finished) r.id: r.number};
    final docs = <(String, DateTime, String), List<DemoTillReceipt>>{};
    for (final r in _finished) {
      final day = _dayOf(r);
      if (day.isBefore(from) || day.isAfter(to)) continue;
      final close = (_drawer?.closedDays ?? const <DayReport>[])
          .where((d) => _drawer!.receiptsOf(d.dayCloseId).contains(r.number))
          .firstOrNull;
      final own = r.kind == 'correction' ? r.number : close?.number ?? '';
      docs.putIfAbsent((own, day, _tillOf(r)), () => []).add(r);
    }
    return TillVatDays(
      days: [
        for (final MapEntry(key: (own, day, till), value: receipts) in docs.entries)
          TillVatDay(
            day: day,
            till: till,
            number: own.isEmpty ? receipts.first.number : own,
            reverses: numbers[receipts.first.correctsId] ?? '',
            receipts: receipts.length,
            currency: _t.currency,
            open: _drawer != null && !_closed(receipts.first.number, day, sale: receipts.first.kind == 'sale'),
            rates: _ratesOf(receipts),
          ),
      ],
    );
  }

  /// The till from [from] to [to] receipt by receipt, by the server's rule: the sales of a day as runs of consecutive numbers,
  /// each correction by itself.
  TillIssued issued(DateTime from, DateTime to) {
    final runs = <List<DemoTillReceipt>>[];
    final receipts = [
      for (final r in _finished)
        if (_dayOf(r) case final day when !day.isBefore(from) && !day.isAfter(to)) r,
    ]..sort((a, b) => _dayOf(a) != _dayOf(b) ? _dayOf(a).compareTo(_dayOf(b)) : _countOf(a).compareTo(_countOf(b)));
    for (final r in receipts) {
      final before = runs.lastOrNull?.last;
      final follows = before != null &&
          before.kind == 'sale' &&
          r.kind == 'sale' &&
          _dayOf(before) == _dayOf(r) &&
          _countOf(before) + 1 == _countOf(r);
      follows ? runs.last.add(r) : runs.add([r]);
    }
    return TillIssued(
      entries: [
        for (final run in runs)
          TillIssuedEntry(
            day: _dayOf(run.first),
            number: run.first.number,
            last: run.last.number,
            receipts: run.length,
            currency: _t.currency,
            reverses: _s.book[run.first.correctsId]?.number ?? '',
            reversedOn: switch (_s.book[run.first.correctsId]) {
              final sale? => _dayOf(sale),
              null => null,
            },
            rates: _ratesOf(run),
          ),
      ],
    );
  }

  /// The count in the number of [r]: its last digits.
  int _countOf(DemoTillReceipt r) => int.parse(RegExp(r'(\d+)\D*$').firstMatch(r.number)?.group(1) ?? '0');

  /// The name of the till [r] was made at; a correction stands at the till of its sale.
  String _tillOf(DemoTillReceipt r) => _drawer?.nameOfTill(r.tillId ?? _s.book[r.correctsId]?.tillId) ?? '';

  /// What [receipts] come to at each rate, the highest first; the category is the business's own.
  List<TillVatRate> _ratesOf(List<DemoTillReceipt> receipts) {
    final sums = <num, ({int gross, int tax})>{};
    for (final s in receipts.expand(_soldOn)) {
      final seen = sums[s.percent] ?? (gross: 0, tax: 0);
      sums[s.percent] = (gross: seen.gross + s.gross, tax: seen.tax + s.tax);
    }
    return [
      for (final percent in sums.keys.toList()..sort((a, b) => b.compareTo(a)))
        if (sums[percent]! case (:final gross, :final tax))
          (percent: percent.toDouble(), category: '', netCents: gross - tax, grossCents: gross),
    ];
  }

  /// The first day of every month the till sold or took back something in.
  List<DateTime> get months => {for (final r in _finished) DateTime(_dayOf(r).year, _dayOf(r).month)}.toList()..sort();

  /// The entries of the closed days: the money in the drawer and by card, what moved in the drawer, the count's difference,
  /// and the sales by rate, goods apart where the chart has an account for them. A correction of a closed day is an entry of
  /// its own.
  List<Posting> postings(DemoTillAccounts book, String Function(num percent) groupOf) => [
    for (final d in _drawer?.closedDays ?? const <DayReport>[]) _day(d, book, groupOf),
    for (final r in _finished)
      if (r.kind == 'correction' && _closed(r.number, _dayOf(r), sale: false))
        Posting(
          journal: PostingJournal.other,
          date: _dayOf(r),
          kind: PostingKind.tillCorrection,
          documentId: r.id,
          documentNumber: r.number,
          lines: [
            ..._soldLines(_soldOn(r), book, _dayOf(r), groupOf),
            ?_line(book, BookRole.customers, -r.totals.grossMinor, _dayOf(r)),
          ],
        ),
  ];

  /// The card sales and the meal vouchers ([kind]) of the closed days that none of [paid] paid whole, the oldest first, each
  /// with what is still to come.
  List<({DateTime day, String kind, int cents})> cardsOpen(Iterable<DemoCardsPaid> paid) => [
    for (final s in _drawer?.cardSales() ?? const <DemoCardDay>[])
      if (DateTime.parse('${s.day}T00:00:00Z') case final day)
        if (paid
                .where((p) => p.tillId == s.tillId && p.day == day && p.kind == s.kind)
                .fold(s.minor, (left, p) => left - p.cents)
            case final left when left != 0)
          (day: day, kind: s.kind, cents: left),
  ];

  /// The entries of the card sales [paid] by the bank: the whole takings leave the card receipts, named by the closing of
  /// their day; the charge the bank kept is an entry of its own.
  List<Posting> cardPostings(Iterable<DemoCardsPaid> paid, DemoTillAccounts book) => [
    for (final p in paid)
      Posting(
        journal: PostingJournal.bank,
        date: p.receivedOn,
        kind: PostingKind.tillCards,
        documentId: p.id,
        documentNumber: _closingOf(p.day),
        valueDate: p.receivedOn,
        bankReference: p.reference,
        lines: [
          ?_line(book, BookRole.bank, p.cents, p.receivedOn),
          ?_line(book, BookRole.cardReceipts, -p.cents, p.receivedOn, group: _waiting(p.kind)),
        ],
      ),
  ];

  /// The qualifier the takings of [kind] wait under on the card receipts; null for cards, whose account it is.
  static String? _waiting(String kind) => kind == 'card' ? null : kind;

  /// The number the closing of [day] has; the day itself where none has one.
  String _closingOf(DateTime day) {
    final text = day.toIso8601String().substring(0, 10);
    return _drawer?.closedDays.where((d) => d.businessDate == text).firstOrNull?.number ?? text;
  }

  /// The entry of the closed day [d].
  Posting _day(DayReport d, DemoTillAccounts book, String Function(num percent) groupOf) {
    final day = DateTime.parse(d.businessDate);
    final numbers = _drawer!.receiptsOf(d.dayCloseId);
    // a correction of the day is an entry of its own
    final sold = [for (final r in _finished) if (r.kind == 'sale' && numbers.contains(r.number)) ..._soldOn(r)];
    final cash = d.salesByTender['cash'] ?? 0, card = d.salesByTender['card'] ?? 0;
    final vouchers = (d.salesByTender['meal_voucher'] ?? 0) - (d.refunds['meal_voucher'] ?? 0);
    final back = d.refunds['cash'] ?? 0;
    final moved = d.paidOutMinor - d.paidInMinor;
    return Posting(
      journal: PostingJournal.other,
      date: day,
      kind: PostingKind.tillDay,
      documentId: d.dayCloseId,
      documentNumber: d.number,
      receipts: (first: d.firstReceipt, last: d.lastReceipt, count: numbers.length),
      lines: [
        ?_line(book, BookRole.cash, cash - back - moved + d.differencesMinor, day),
        ?_line(book, BookRole.cardReceipts, card, day),
        ?_line(book, BookRole.cardReceipts, vouchers, day, group: 'meal_voucher'),
        ?_line(book, BookRole.customers, back + (d.refunds['meal_voucher'] ?? 0), day),
        ?_line(book, BookRole.clearing, moved, day),
        ?_line(book, BookRole.cashDifference, -d.differencesMinor, day),
        ..._soldLines(sold, book, day, groupOf),
      ],
    );
  }

  /// [minor] on the account of [role], on the debit side when above zero; null where there is nothing to book.
  PostingLine? _line(DemoTillAccounts book, BookRole role, int minor, DateTime day, {String? group}) {
    final code = minor == 0 ? null : book.code(role, day, qualifier: group);
    if (code == null) return null;
    AccountingAmount side(int amount) => AccountingAmount(_t.currency, amount > 0 ? amount : 0);
    return PostingLine(role: role, qualifier: group, accountCode: code, debit: side(minor), credit: side(-minor));
  }

  /// The revenue and the tax of [sold], one line for each rate and kind.
  List<PostingLine> _soldLines(
    List<_Sold> sold,
    DemoTillAccounts book,
    DateTime day,
    String Function(num percent) groupOf,
  ) {
    BookRole goodsOn(String group) => book.goodsRole(BookRole.revenueGoods, BookRole.revenue, day, qualifier: group);
    final sums = <(num, bool), ({int net, int tax})>{};
    for (final s in sold) {
      final seen = sums[(s.percent, s.goods)] ?? (net: 0, tax: 0);
      sums[(s.percent, s.goods)] = (net: seen.net + s.gross - s.tax, tax: seen.tax + s.tax);
    }
    return [
      for (final MapEntry(key: (percent, goods), value: sum) in sums.entries) ...[
        ?_line(
          book,
          goods ? goodsOn(groupOf(percent)) : BookRole.revenue,
          -sum.net,
          day,
          group: groupOf(percent),
        ),
        ?_line(book, BookRole.vatOutput, -sum.tax, day, group: groupOf(percent)),
      ],
    ];
  }
}
