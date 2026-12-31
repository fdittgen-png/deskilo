// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the law counts money received, an invoice counts for the limit for small businesses on the day it is paid: the app's
// twin of the server's small_business_sold_when_paid, on the cases of pgTAP 1563, with the same figures.
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/accounting_view.dart';
import 'package:deskilo/features/money/domain/small_business_paid.dart';
import 'package:deskilo/features/money/domain/small_business_threshold.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'goods_due_fixture.dart';

/// One line of an invoice: what it costs, and whether it sells goods.
InvoiceLine _line(int cents, {bool goods = false}) =>
    InvoiceLine(label: 'Sold', amountCents: cents, sells: goods ? 'goods' : 'service');

/// An invoice issued on [on]; with [groups] it asks for those invoices together.
Invoice _invoice(String id, DateTime on, List<InvoiceLine> lines, {
  List<Invoice> groups = const [],
  String currency = 'EUR',
  String? exigibility,
}) {
  final total = lines.fold(0, (sum, l) => sum + l.amountCents);
  return Invoice(
    id: id, workspaceId: 'ws-1', memberId: 'm', number: id, issuedAt: on, period: '', title: id, lines: lines, totalCents: total,
    currency: currency, memberName: '', memberAddress: '', workspaceName: '', workspaceAddress: '', issuerName: '', signature: '',
    legalSnapshot: exigibility == null
        ? null
        : {'vat_exigibility': exigibility, 'seller_country': 'FR', if (exigibility == 'payment') 'vat_exigibility_goods': 'delivery'},
    kind: groups.isEmpty ? InvoiceKind.full : InvoiceKind.settlement,
    settles: [for (final g in groups) SettledSource(invoiceId: g.id, number: g.number, totalCents: g.totalCents)],
    vatTotals: [InvoiceVatTotal(percent: 0, category: 'E', grossCents: total, netCents: total, vatCents: 0)],
  );
}

/// The books of a business: its invoices with what came in for them.
class _Books {
  _Books({this.countedOn = CountedOn.paid, this.option});

  /// Which day counts, and what the business chose for its VAT.
  final CountedOn countedOn;
  final VatTaxPointOption? option;
  final _invoices = <Invoice>[];
  final _matches = <String, InvoiceMatch>{};
  final _payments = <String, List<TaxPointPayment>>{};

  /// Keeps [invoice] with its [payments]; [confirmed] is what counts as paid when the payments say something else.
  void add(Invoice invoice, {List<(DateTime, int)> payments = const [], int? confirmed, bool givenUp = false, bool pending = false}) {
    _invoices.add(invoice);
    if (payments.isEmpty && !givenUp) return;
    _payments[invoice.id] = [for (final (on, cents) in payments) if (!pending) TaxPointPayment(on, cents)];
    _matches[invoice.id] = InvoiceMatch(
      invoiceId: invoice.id,
      paidCents: confirmed ?? payments.fold(0, (sum, p) => sum + p.$2),
      resolution: 'exact',
      status: pending ? 'pending' : 'confirmed',
      matchedAt: payments.isEmpty ? DateTime(2026, 4, 5) : payments.last.$1,
      writeoffAt: givenUp ? DateTime(2026, 4, 5) : null,
    );
  }

  /// What the year [year] took in: the turnover, its goods and services, then what is open and how many invoices that is.
  (int, int, int, int, int) sums(int year) {
    final paid = read(year);
    final own = paid.sold.where((s) => s.day.year == year && s.currency == 'EUR').toList();
    final goods = own.fold(0, (sum, s) => sum + s.goods);
    final services = own.fold(0, (sum, s) => sum + s.services);
    return (goods + services, goods, services, paid.open.unpaidMinor, paid.open.unpaidCount);
  }

  PaidInvoices read(int year) {
    final view = accountingView(_invoices, _matches);
    return PaidInvoices.of(
      (
        invoices: view.invoices,
        matches: view.matches,
        instalments: accountingInstalments(_invoices, _matches, _payments),
        givenUp: invoicesGivenUp(_invoices, _matches),
        dueBy: (i) {
          final basis = vatTaxPointBasis('FR', option, reference: ActiveTaxReference.current);
          return declaredBasisOf(i, basis, reference: ActiveTaxReference.current).rule;
        },
      ),
      countedOn: countedOn,
      year: year,
      currency: 'EUR',
      dayOf: (at) => DateTime(at.year, at.month, at.day),
    );
  }
}

void main() {
  test('issued on 31 December and paid on 2 January, it counts in January; until then it is open', () {
    final books = _Books()
      ..add(_invoice('F1', DateTime(2025, 12, 31), [_line(10000)]), payments: [(DateTime(2026, 1, 2, 10), 10000)]);
    expect(books.sums(2025), (0, 0, 0, 10000, 1));
    expect(books.sums(2026), (10000, 0, 10000, 0, 0));
  });

  test('a part counts its part of goods and services, and the last one takes the rest', () {
    final books = _Books()
      ..add(
        _invoice('F1', DateTime(2025, 12), [_line(3334, goods: true), _line(6666), _line(1)]),
        payments: [(DateTime(2025, 12, 10), 3333), (DateTime(2026, 1, 10), 3333), (DateTime(2026, 2, 10), 3335)],
      );
    expect(books.sums(2025), (3333, 1111, 2222, 6668, 1));
    expect(books.sums(2026), (6668, 2223, 4445, 0, 0));
  });

  test('a payment that waits for its approval has not come in', () {
    final books = _Books()..add(_invoice('F1', DateTime(2026, 3), [_line(500)]), payments: [(DateTime(2026, 3, 2), 500)], pending: true);
    expect(books.sums(2026), (0, 0, 0, 500, 1));
  });

  test('a grouping pays its invoices in their order, each payment on its day', () {
    final first = _invoice('F2', DateTime(2025, 11), [_line(1000)]);
    final second = _invoice('F3', DateTime(2025, 11, 2), [_line(700, goods: true)]);
    final books = _Books()
      ..add(first)
      ..add(second)
      ..add(
        _invoice('F4', DateTime(2025, 12), [_line(1700)], groups: [first, second]),
        payments: [(DateTime(2025, 12, 15), 1200), (DateTime(2026, 1, 15), 500)],
      );
    expect(books.sums(2025), (1200, 200, 1000, 500, 1));
    expect(books.sums(2026), (500, 500, 0, 0, 0));
  });

  test('a credit note counts when its money goes back, and is open until then', () {
    final note = _invoice('F5', DateTime(2026, 2), [_line(-600)]);
    expect((_Books()..add(note)).sums(2026), (0, 0, 0, -600, 1));
    final back = _Books()..add(note, payments: [(DateTime(2026, 2, 10), 200), (DateTime(2026, 2, 20), 400)]);
    expect(back.sums(2026), (-600, 0, -600, 0, 0));
    expect([for (final s in back.read(2026).sold) (s.day.day, s.services)], [(10, -200), (20, -400)]);
  });

  test('money above the total does not count, and what was given up is not waited for', () {
    final grouped = _invoice('F8', DateTime(2026, 4, 2), [_line(400)]);
    final books = _Books()
      ..add(_invoice('F6', DateTime(2026, 3), [_line(1000)]), payments: [(DateTime(2026, 3, 5), 800), (DateTime(2026, 3, 6), 900)])
      ..add(_invoice('F7', DateTime(2026, 4), [_line(1000)]), payments: [(DateTime(2026, 4, 5), 300)], givenUp: true)
      ..add(grouped)
      ..add(_invoice('F9', DateTime(2026, 4, 3), [_line(400)], groups: [grouped]), givenUp: true)
      ..add(_invoice('F10', DateTime(2026, 5), [_line(500), _line(-500)]));
    expect(books.sums(2026), (1300, 0, 1300, 0, 0));
  });

  test('money without a day is named in each year it can belong to, neither counted nor called open', () {
    final books = _Books()
      ..add(
        _invoice('F1', DateTime(2025, 12, 20), [_line(1000)]),
        payments: [(DateTime(2025, 12, 28), 300), (DateTime(2026, 1, 5), 200)],
        confirmed: 900,
      );
    expect(books.sums(2025), (300, 0, 300, 300, 1));
    expect(books.sums(2026), (200, 0, 200, 100, 1));
    for (final year in [2025, 2026]) {
      expect(books.read(year).open.undated, [(number: 'F1', currency: 'EUR', amountMinor: 400)]);
    }
    expect(books.read(2027).open.undated, isEmpty);
  });

  test('another currency is named, paid or not, and changes no sum', () {
    final books = _Books()
      ..add(_invoice('F2', DateTime(2026, 2), [_line(900)], currency: 'CHF'), payments: [(DateTime(2026, 2, 5), 300)]);
    expect(books.sums(2026), (0, 0, 0, 0, 0));
    expect([for (final s in books.read(2026).sold) (s.day, s.services)], unorderedEquals([(DateTime(2026, 2), 600), (DateTime(2026, 2, 5), 300)]));
  });

  group('where an invoice counts on the day its VAT falls due', () {
    _Books french({VatTaxPointOption? option}) => _Books(countedOn: CountedOn.taxDue, option: option);

    test('a service counts when it is paid, each part on its day', () {
      final books = french()
        ..add(
          _invoice('F1', DateTime(2026, 12), [_line(10000)], exigibility: 'payment'),
          payments: [(DateTime(2026, 12, 31), 4000), (DateTime(2027, 1, 2), 6000)],
        );
      expect(books.sums(2026), (4000, 0, 4000, 6000, 1));
      expect(books.sums(2027), (6000, 0, 6000, 0, 0));
    });

    test('a business that chose invoices counts them the day they are issued, and waits for nothing', () {
      final books = french(option: VatTaxPointOption.invoice)
        ..add(_invoice('F1', DateTime(2026, 12, 31), [_line(10000)]), payments: [(DateTime(2027, 1, 2), 10000)])
        ..add(_invoice('F2', DateTime(2026, 12, 30), [_line(-500)]));
      expect(books.sums(2026), (9500, 0, 9500, 0, 0));
      expect(books.sums(2027), (0, 0, 0, 0, 0));
    });

    test('what an invoice says stays true when the business chooses again', () {
      final books = french(option: VatTaxPointOption.invoice)
        ..add(_invoice('F1', DateTime(2026, 12, 31), [_line(700)], exigibility: 'payment'), payments: [(DateTime(2027, 1, 2), 700)]);
      expect(books.sums(2027), (700, 0, 700, 0, 0));
      final before = french()
        ..add(_invoice('F1', DateTime(2026, 12, 31), [_line(700)], exigibility: 'invoice'), payments: [(DateTime(2027, 1, 2), 700)]);
      expect(before.sums(2026), (700, 0, 700, 0, 0));
    });

    test('goods count on the day of their delivery, the services beside them when they are paid', () {
      final books = french()
        ..add(
          _invoice('F1', DateTime(2027, 1, 5), [dueLine('goods', 3000, 0, '2026-12-20'), _line(1000)], exigibility: 'payment'),
          payments: [(DateTime(2027, 1, 10), 2000)],
        )
        ..add(_invoice('F2', DateTime(2027, 1, 6), [dueLine('goods', 800, 0, null)], exigibility: 'payment'));
      expect(books.sums(2026), (3000, 3000, 0, 0, 0));
      expect(books.sums(2027), (1300, 800, 500, 500, 1), reason: 'half of the money pays half of the service');
    });
  });

  test('the data says which day counts: Germany the money, France the day the VAT falls due, a country without the row the day of issue', () {
    expect(countedOnOf('DE', asOf: '2026-06-01').countedOn, CountedOn.paid);
    expect(countedOnOf('DE', asOf: '2024-12-31').countedOn, CountedOn.issued);
    expect(countedOnOf('FR', asOf: '2026-07-01').countedOn, CountedOn.taxDue);
    expect(countedOnOf('FR', asOf: '2026-06-30').countedOn, CountedOn.issued);
    for (final country in ['AT', 'CH', '']) {
      expect(countedOnOf(country, asOf: '2026-06-01').countedOn, CountedOn.issued, reason: country);
    }
  });
}
