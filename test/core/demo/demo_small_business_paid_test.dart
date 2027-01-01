// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the law counts money received, the Demo gives the figures of the server (pgTAP 1563, its workspace 101) for the same
// invoices and payments, and those of its own VAT return on receipts.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/money/demo_book_matches.dart';
import 'package:deskilo/core/demo/data/money/demo_small_business_turnover.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/routing/demo_space_till_ports.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/small_business_threshold.dart';
import 'package:deskilo/features/money/domain/small_business_turnover.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../features/money/goods_due_fixture.dart';

/// The Demo's money with invoices and what came in for them.
class _Books {
  /// The books as they stand in June of [today].
  _Books({int today = 2026}) : money = DemoMoney(clock: () => DateTime(today, 6, 1, 12));

  final DemoMoney money;

  /// Issues [id] on [on] for [services] and [goods]; with [groups] it asks for those invoices together.
  void issue(String id, DateTime on, {List<int> services = const [], int goods = 0, List<String> groups = const []}) {
    final lines = [
      if (goods != 0) InvoiceLine(label: 'Goods', amountCents: goods, sells: 'goods'),
      for (final s in services) InvoiceLine(label: 'Service', amountCents: s, sells: 'service'),
    ];
    final total = lines.fold(0, (sum, l) => sum + l.amountCents);
    money.invoices.add(
      Invoice(
        id: id, workspaceId: 'ws-1', memberId: 'm', number: id, issuedAt: on, period: '', title: id, lines: lines, totalCents: total,
        currency: 'EUR', memberName: '', memberAddress: '', workspaceName: '', workspaceAddress: '', issuerName: '', signature: '',
        kind: groups.isEmpty ? InvoiceKind.full : InvoiceKind.settlement,
        settles: [
          for (final g in money.invoices)
            if (groups.contains(g.id)) SettledSource(invoiceId: g.id, number: g.number, totalCents: g.totalCents),
        ],
        vatTotals: [InvoiceVatTotal(percent: 0, category: 'E', grossCents: total, netCents: total, vatCents: 0)],
      ),
    );
  }

  /// Records [payments] of [id], each on its day; [givenUp] when nobody waits for the rest.
  void pay(String id, List<(DateTime, int)> payments, {bool givenUp = false}) {
    InvoiceMatch match(DateTime at, int cents) => InvoiceMatch(
      invoiceId: id, paidCents: cents, resolution: 'exact', matchedAt: at, writeoffAt: givenUp ? DateTime(2026, 4, 5) : null,
    );
    money.invoiceMatchesStore[id] = match(payments.last.$1, payments.fold(0, (sum, p) => sum + p.$2));
    money.invoiceMatchPaymentsStore[id] = [for (final (at, cents) in payments) match(at, cents)];
  }

  /// What the Demo answers for [year] in [country].
  Future<SmallBusinessTurnover> answer(int year, {String country = 'DE'}) async =>
      (await DemoSmallBusinessTurnover.of(money).read((workspaceId: 'ws-1', country: country, currency: 'EUR', year: year)))!;
}

/// The invoices and payments of the server's test.
_Books _asOnTheServer() {
  final books = _Books()
    ..issue('F1001', DateTime(2025, 12, 31), services: [10000])
    ..pay('F1001', [(DateTime(2026, 1, 2, 10), 10000)])
    ..issue('F1002', DateTime(2025, 11), services: [1000])
    ..issue('F1003', DateTime(2025, 11, 2), goods: 700)
    ..issue('F1004', DateTime(2025, 12), services: [1700], groups: ['F1002', 'F1003'])
    ..pay('F1004', [(DateTime(2025, 12, 15), 1200), (DateTime(2026, 1, 15), 500)])
    ..issue('F1005', DateTime(2026, 2), services: [-600])
    ..issue('F1006', DateTime(2026, 3), services: [1000])
    ..pay('F1006', [(DateTime(2026, 3, 5), 800), (DateTime(2026, 3, 6), 900)])
    ..issue('F1007', DateTime(2026, 4), services: [1000])
    ..pay('F1007', [(DateTime(2026, 4, 5), 300)], givenUp: true)
    ..issue('F1008', DateTime(2026, 4, 2), services: [400])
    ..issue('F1009', DateTime(2026, 4, 3), services: [400], groups: ['F1008'])
    ..pay('F1009', [(DateTime(2026, 4, 5), 0)], givenUp: true)
    ..issue('F1010', DateTime(2026, 5), services: [500, -500]);
  books.money.invoiceMatchesStore['F1005'] = InvoiceMatch(
    invoiceId: 'F1005', paidCents: 600, resolution: 'exact', matchedAt: DateTime(2026, 2, 20),
  );
  books.money.creditNoteRefundsStore['F1005'] = [
    CreditNoteRefund(invoiceId: 'F1005', amountCents: 200, paidAt: DateTime(2026, 2, 10)),
    CreditNoteRefund(invoiceId: 'F1005', amountCents: 400, paidAt: DateTime(2026, 2, 20)),
  ];
  return books;
}

void main() {
  test('groupings, a credit note, too much money and write-offs give the figures of the server', () async {
    final books = _asOnTheServer();
    final before = await books.answer(2025);
    final now = await books.answer(2026);
    expect((before.countedOn, before.turnoverMinor, before.unpaidMinor, before.unpaidCount), (CountedOn.paid, 1200, 10500, 2));
    expect((now.countedOn, now.turnoverMinor, now.unpaidMinor, now.unpaidCount), (CountedOn.paid, 11200, 0, 0));
    expect([...before.undated, ...now.undated, ...before.notCounted, ...now.notCounted], isEmpty);
  });

  /// The net the VAT return of the Demo has in [year], on the basis of its business.
  int returned(_Books books, int year) {
    final view = demoBooksOf(books.money);
    final points = vatTaxPointLedger(
      view.invoices,
      matches: view.matches,
      instalments: view.instalments,
      basis: books.money.vatReturnBasis,
      reference: ActiveTaxReference.current,
      dayOf: (at) => DateTime(at.year, at.month, at.day),
    );
    return points.where((p) => p.on.year == year).fold<int>(0, (sum, p) => sum + p.grossCents - p.vatCents);
  }

  test('the VAT return of the Demo on receipts has the same net in each year', () async {
    final books = _asOnTheServer();
    books.money.vatReturnBasis = vatTaxPointBasis('DE', VatTaxPointOption.cash, reference: ActiveTaxReference.current);
    for (final year in [2025, 2026]) {
      expect((await books.answer(year)).turnoverMinor, returned(books, year), reason: '$year');
    }
  });

  /// The French invoices of the server's test (1563_small_business_limit_by_tax_point.sql) in a Demo on [option].
  _Books french(VatTaxPointOption? option, List<Invoice> invoices) {
    final books = _Books(today: 2027);
    books.money.vatReturnBasis = vatTaxPointBasis('FR', option, reference: ActiveTaxReference.current);
    books.money.invoices.addAll(invoices);
    return books;
  }

  /// A service of [cents] in a line of its own.
  InvoiceLine service(int cents) => InvoiceLine(label: 'Service', amountCents: cents, sells: 'service');

  /// The turnover, its open part and the number of open invoices in 2025 and in 2026.
  Future<List<(int, int, int)>> yearsOf(_Books books) async => [
    for (final year in [2026, 2027])
      if (await books.answer(year, country: 'FR') case final t) (t.turnoverMinor, t.unpaidMinor, t.unpaidCount),
  ];

  test('France: a service when it is paid, goods on their delivery, with the figures of the server and of the return', () async {
    final books = french(null, [
      dueInvoice('F2001', DateTime(2026, 12), [service(10000)]),
      dueInvoice('F2004', DateTime(2026, 12, 31), [service(600)], legal: byInvoices),
      dueInvoice('F2002', DateTime(2027, 1, 5), [dueLine('goods', 3000, 0, '2026-12-20'), service(1000)]),
      dueInvoice('F2003', DateTime(2027, 1, 6), [dueLine('goods', 800, 0, null)]),
    ])
      ..pay('F2001', [(DateTime(2026, 12, 31, 23, 30), 4000), (DateTime(2027, 1, 2), 6000)])
      ..pay('F2002', [(DateTime(2027, 1, 10), 2000)]);
    expect(await yearsOf(books), [(7600, 6000, 1), (7300, 500, 1)]);
    expect((await books.answer(2027, country: 'FR')).countedOn, CountedOn.taxDue);
    expect([for (final year in [2026, 2027]) returned(books, year)], [7600, 7300]);
  });

  test('France: a business that chose invoices counts a service when it is invoiced', () async {
    final books = french(VatTaxPointOption.invoice, [
      dueInvoice('F2101', DateTime(2026, 12, 31), [service(10000)], legal: byInvoices),
      dueInvoice('F2103', DateTime(2026, 12, 30), [service(-500)], legal: const {'seller_country': 'FR'}),
      dueInvoice('F2102', DateTime(2026, 12, 31), [service(700)]),
      dueInvoice('F2104', DateTime(2026, 12, 29), [service(300)], legal: byInvoices),
    ])
      ..pay('F2101', [(DateTime(2027, 1, 2), 10000)])
      ..pay('F2102', [(DateTime(2027, 1, 2), 700)])
      ..pay('F2104', [(DateTime(2027, 1, 3), 300)]);
    expect(await yearsOf(books), [(9800, 700, 1), (700, 0, 0)]);
    expect([for (final year in [2026, 2027]) returned(books, year)], [9800, 700]);
  });

  test('France: only the part of the service in money without a day is named', () async {
    final books = french(null, [
      dueInvoice('F2201', DateTime(2027, 2), [dueLine('goods', 1000, 0, null), service(1000)]),
    ])..pay('F2201', [(DateTime(2027, 2, 5), 400)]);
    books.money.invoiceMatchesStore['F2201'] = books.money.invoiceMatchesStore['F2201']!.copyWith(paidCents: 1000);
    final t = await books.answer(2027, country: 'FR');
    expect((t.turnoverMinor, t.unpaidMinor, t.unpaidCount), (1200, 500, 1));
    expect(t.undated, [(number: 'F2201', currency: 'EUR', amountMinor: 300)]);
  });

  test('France: each year has its own rule, so an invoice of December 2025 paid in January 2026 stands in both', () async {
    final books = french(null, [
      dueInvoice('F1701', DateTime(2025, 12, 20), [service(3500)]),
      dueInvoice('F1702', DateTime(2025, 11), [dueLine('goods', 700, 0, null)]),
    ])..pay('F1701', [(DateTime(2026, 1, 5), 3500)]);
    final before = await books.answer(2025, country: 'FR');
    final after = await books.answer(2026, country: 'FR');
    expect((before.countedOn, before.turnoverMinor, before.unpaidMinor), (CountedOn.issued, 4200, 0));
    expect((after.countedOn, after.turnoverMinor, after.unpaidMinor), (CountedOn.taxDue, 3500, 0));
  });

  test('goods delivered under the old rule and invoiced under the new one are named, as on the server (pgTAP 1565)', () async {
    final books = french(null, [
      dueInvoice('F3001', DateTime(2026, 1, 5), [dueLine('goods', 3000, 0, '2025-12-20'), service(1000)]),
      dueInvoice('F3002', DateTime(2026, 1, 6), [dueLine('goods', 500, 0, '2024-11-30'), dueLine('goods', 200, 0, '2026-01-02')]),
      dueInvoice('F3003', DateTime(2025, 12, 30), [dueLine('goods', 70, 0, '2025-12-28')]),
      dueInvoice('F3004', DateTime(2026, 2), [dueLine('goods', 80, 0, '2026-01-30')]),
      dueInvoice('F3006', DateTime(2026, 1, 20), [dueLine('goods', -3000, 0, '2025-12-20')], credits: 'F3001'),
      dueInvoice('F3007', DateTime(2026, 1, 21), [dueLine('goods', 600, 0, '2025-12-20')], currency: 'USD'),
      dueInvoice('F3008', DateTime(2027, 1, 4), [dueLine('goods', 40, 0, '2026-12-28')]),
    ])..pay('F3001', [(DateTime(2026, 1, 10), 4000)]);
    final years = [for (final year in [2025, 2026, 2027]) await books.answer(year, country: 'FR')];
    expect([for (final t in years) t.betweenRules], [
      isEmpty,
      [(number: 'F3001', currency: 'EUR', amountMinor: 3000), (number: 'F3002', currency: 'EUR', amountMinor: 500)],
      isEmpty,
    ]);
    expect(years[1].betweenRulesMinor, 3500);
    expect([for (final t in years) t.countedOnConfirmed], [true, false, false]);
    final germany = await books.answer(2026);
    expect((germany.countedOnConfirmed, germany.betweenRules.length), (true, 0));
  });

  test('money that came in under the old rule is named once with the goods, and nothing is lost (pgTAP 1565)', () async {
    final lille = french(null, [
      dueInvoice('F3401', DateTime(2026, 1, 5), [
        dueLine('goods', 3000, 0, '2025-12-20'),
        dueLine('goods', 500, 0, '2026-01-04'),
        service(1000),
      ]),
      dueInvoice('F3402', DateTime(2026, 1, 6), [service(600)], legal: byInvoices),
      dueInvoice('F3403', DateTime(2026, 1, 7), [service(700)]),
      dueInvoice('F3404', DateTime(2027, 1, 2), [service(800)]),
    ])
      ..pay('F3401', [(DateTime(2025, 12, 28), 1500), (DateTime(2026, 1, 8), 3000)])
      ..pay('F3402', [(DateTime(2025, 12, 28), 600)])
      ..pay('F3404', [(DateTime(2026, 12, 20), 800)]);
    // confirmed in December, while no payment says when
    lille.money.invoiceMatchesStore['F3403'] = InvoiceMatch(
      invoiceId: 'F3403', paidCents: 700, resolution: 'exact', matchedAt: DateTime(2025, 12, 30),
    );
    final year = await lille.answer(2026, country: 'FR');
    expect(year.betweenRules, [
      (number: 'F3401', currency: 'EUR', amountMinor: 3333),
      (number: 'F3403', currency: 'EUR', amountMinor: 700),
    ]);
    expect(year.turnoverMinor + year.betweenRulesMinor, 4500 + 600 + 700 + 800);
    expect((year.turnoverMinor, year.unpaidMinor), (2567, 0));
    expect((await lille.answer(2027, country: 'FR')).betweenRules, isEmpty);

    final bonn = _Books()
      ..issue('F3501', DateTime(2025, 1, 5), goods: 600, services: [400])
      ..pay('F3501', [(DateTime(2024, 12, 20), 400), (DateTime(2025, 1, 10), 600)]);
    final turn = await bonn.answer(2025);
    expect(turn.turnoverMinor, 600);
    expect(turn.betweenRules, [(number: 'F3501', currency: 'EUR', amountMinor: 400)]);
    expect((await bonn.answer(2026)).betweenRules, isEmpty);
  });

  test('a limit passed by what was invoiced is not passed before the money is there', () async {
    final books = _Books()..issue('F1', DateTime(2026, 3), services: [2600000]);
    final open = await books.answer(2026);
    expect((open.turnoverMinor, open.unpaidMinor, open.unpaidMatters), (0, 2600000, true));
    expect(open.limits.where((l) => l.passedOn != null), isEmpty);
    books.pay('F1', [(DateTime(2026, 5, 3), 2600000)]);
    expect((await books.answer(2026)).limits.singleWhere((l) => l.passedOn != null).passedOn, DateTime(2026, 5, 3));
  });

  test('a country without the row counts by the day of issue, paid or not', () async {
    final books = _asOnTheServer();
    final before = await books.answer(2025, country: 'AT');
    expect((before.countedOn, before.turnoverMinor, before.unpaidMinor, before.unpaidCount), (CountedOn.issued, 11700, 0, 0));
  });

  test('what the till sold counts beside the invoices paid, and no invoice twice', () async {
    final fixture = DemoFixture.build();
    final money = fixture.space(DemoSpaceKey.home).money;
    final ask = (workspaceId: DemoSpaceKey.home.id, country: 'DE', currency: 'EUR', year: money.clock().year);
    money.till = () => null; // the same books before the business has a till
    final invoicesAlone = await DemoSmallBusinessTurnover.of(money).read(ask);
    DemoTills.on(fixture).join(DemoSpaceKey.home, money);
    final both = await DemoSmallBusinessTurnover.of(money).read(ask);
    final till = [
      for (final r in money.till()!.soldNet)
        if (r.day.year == ask.year && r.currency == 'EUR') r.goods + r.services,
    ].fold(0, (a, b) => a + b);
    expect(till, greaterThan(0));
    expect(both!.turnoverMinor - invoicesAlone!.turnoverMinor, till);
    expect(both.unpaidMinor, invoicesAlone.unpaidMinor);
  });
}
