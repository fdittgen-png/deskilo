// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The French sales report lists every sale on its day: a service on the day of its invoice although its VAT waits for the
// money, a deposit as money only, the final invoice with what it states after the deposit. For every case the VAT of the
// goods sold and of the money received is that of the return, which the return's own functions compute here.
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/fr_ereporting.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fr_ereport.dart';
import 'goods_due_fixture.dart';

const _person = {'buyer_capacity': 'consumer', 'buyer_country': 'FR'};
const _business = {'buyer_capacity': 'business', 'buyer_country': 'BE'};

/// The line of a deposit of [gross] cents [asked] for goods or a service.
InvoiceLine _asked(String asked, int gross, String day) =>
    dueLine(asked == 'goods' ? 'goods' : 'general', gross, 20, day, deposit: {'role': 'asked', 'for': asked});

/// The line that takes that deposit off again: a copy of it, its day too.
InvoiceLine _off(String asked, int gross, String day) => dueLine(
  asked == 'goods' ? 'goods' : 'general', -gross, 20, day,
  deposit: {'role': 'deducted', 'for': asked, 'invoice_id': 'DEP'},
);

/// The invoice [number] of [day] to a private person, or [abroad] to a business in Belgium.
Invoice _sold(String number, DateTime day, List<InvoiceLine> lines, {bool abroad = false, Map<String, Object?> legal = goodsApart, String? credits}) =>
    dueInvoice(number, day, lines, legal: {...legal, ...abroad ? _business : _person}, credits: credits).copyWith(
      buyerParty: abroad
          ? const InvoiceParty(name: 'B', country: 'BE', vatId: 'BE0123456789')
          : const InvoiceParty(name: 'Ada', country: 'FR'),
    );

/// [cents] of money for the invoice [id] on [on].
Map<String, InvoiceMatch> _paid(String id, int cents, DateTime on) =>
    {id: InvoiceMatch(invoiceId: id, paidCents: cents, resolution: 'under_accepted', matchedAt: on)};

/// The report of [month], one text for each line of it, and that its VAT is the return's.
List<String> _report(List<Invoice> invoices, Map<String, InvoiceMatch> paid, DateTime month, {bool onReceipts = true}) {
  final end = DateTime(month.year, month.month + 1, 0);
  final r = frEReport(
    invoices,
    start: month,
    end: end,
    matches: paid,
    basis: EReportingBasis(homeCountry: 'FR', onReceipts: onReceipts),
    dayOf: dueDay,
    reference: ActiveTaxReference.current,
  );
  if (r.isComplete) {
    final declared = vatDeclarationLinesOf(
      vatTaxPointLedger(
        invoices,
        matches: paid,
        basis: (onReceipts ? VatTaxPointBasis.receipt : VatTaxPointBasis.invoiceDate).forReturnOf('FR'),
        reference: ActiveTaxReference.current,
        dayOf: dueDay,
      ),
      month,
      end,
    ).fold(0, (s, l) => s + l.vatCents);
    final reported = [
      // where the seller chose invoices the services count on their invoice, as the return has them
      for (final t in [...r.b2cTransactions, ...r.internationalTransactions])
        if (t.category == 'TLB1' || (!onReceipts && t.category.isNotEmpty)) t.vatCents,
      for (final p in [...r.b2cPayments, ...r.internationalPayments]) p.vatCents,
    ].fold(0, (s, c) => s + c);
    expect(reported, declared, reason: 'the VAT of the return of ${isoDay(month)}');
  }
  return [
    for (final t in r.b2cTransactions) 'sale ${isoDay(t.on)} ${t.category} ${t.netCents} + ${t.vatCents}',
    for (final t in r.internationalTransactions)
      'abroad ${isoDay(t.on)} ${t.category.isEmpty ? '-' : t.category} ${t.netCents} + ${t.vatCents} ${t.invoiceNumber}',
    for (final p in r.b2cPayments) 'money ${isoDay(p.on)} ${p.grossCents} of it ${p.vatCents}',
    for (final p in r.internationalPayments) 'money abroad ${isoDay(p.on)} ${p.grossCents} of it ${p.vatCents} ${p.invoiceNumber}',
    for (final u in r.unresolved) 'open ${u.number} ${u.reasons.map((x) => x.code).join(',')}',
  ];
}

final _november = DateTime(2026, 11);
final _december = DateTime(2026, 12);
final _january = DateTime(2027);
final _february = DateTime(2027, 2);
final _tenNovember = DateTime(2026, 11, 10);
final _fiveDecember = DateTime(2026, 12, 5);
final _tenJanuary = DateTime(2027, 1, 10);

void main() {
  setUp(() => WorkspaceTime.install('Europe/Paris'));
  tearDown(WorkspaceTime.reset);

  /// The reports of November to February, by the month's number.
  Map<int, List<String>> year(List<Invoice> invoices, Map<String, InvoiceMatch> paid, {bool onReceipts = true}) => {
    for (final m in [_november, _december, _january, _february]) m.month: _report(invoices, paid, m, onReceipts: onReceipts),
  };

  test('a service to a private person: the sale on the day of its invoice, the money on its own', () {
    final invoice = _sold('S', _fiveDecember, [dueLine('general', 60000, 20, '2026-12-05')]);
    expect(year([invoice], _paid('S', 30000, _tenJanuary)), {
      11: isEmpty,
      12: ['sale 2026-12-05 TPS1 50000 + 10000'],
      1: ['money 2027-01-10 30000 of it 5000'],
      2: isEmpty,
    });
  });

  test('goods after a deposit: the deposit is money, the delivery what is left, the rest of the money nothing', () {
    final deposit = _sold('DEP', _tenNovember, [_asked('goods', 36000, '2026-11-10')]);
    final last = _sold('F', _fiveDecember, [dueLine('goods', 120000, 20, '2026-12-05'), _off('goods', 36000, '2026-11-10')]);
    expect(year([deposit, last], {..._paid('DEP', 36000, _tenNovember), ..._paid('F', 84000, _tenJanuary)}), {
      11: ['money 2026-11-10 36000 of it 6000'],
      12: ['sale 2026-12-05 TLB1 70000 + 14000'],
      1: isEmpty,
      2: isEmpty,
    });
  });

  test('a service after a deposit: the sale is what the final invoice states, on its day', () {
    final deposit = _sold('DEP', _tenNovember, [_asked('service', 36000, '2026-11-10')]);
    final last = _sold('F', _fiveDecember, [dueLine('general', 120000, 20, '2026-12-05'), _off('service', 36000, '2026-11-10')]);
    expect(year([deposit, last], {..._paid('DEP', 36000, _tenNovember), ..._paid('F', 84000, _tenJanuary)}), {
      11: ['money 2026-11-10 36000 of it 6000'],
      12: ['sale 2026-12-05 TPS1 70000 + 14000'],
      1: ['money 2027-01-10 84000 of it 14000'],
      2: isEmpty,
    });
  });

  test('a deposit that nobody has paid is nothing, and goods the deposit paid whole are no sale of 0.00', () {
    final deposit = _sold('DEP', _tenNovember, [_asked('goods', 36000, '2026-11-10')]);
    final last = _sold('F', _fiveDecember, [dueLine('goods', 36000, 20, '2026-12-05'), _off('goods', 36000, '2026-11-10')]);
    expect(_report([deposit], const {}, _november), isEmpty);
    expect(_report([deposit, last], _paid('DEP', 36000, _tenNovember), _december), isEmpty);
  });

  group('a business abroad', () {
    test('a service is listed as an invoice when it is sold, and its money when it comes', () {
      final invoice = _sold('S', _fiveDecember, [dueLine('general', 60000, 20, '2026-12-05')], abroad: true);
      expect(year([invoice], _paid('S', 30000, _tenJanuary)), {
        11: isEmpty,
        12: ['abroad 2026-12-05 TPS1 50000 + 10000 S'],
        1: ['money abroad 2027-01-10 30000 of it 5000 S'],
        2: isEmpty,
      });
    });

    for (final percent in [20.0, 0.0]) {
      test('a deposit for goods at ${percent.toInt()} % is listed as an invoice, not refused and no delivery', () {
        final line = dueLine('goods', 36000, percent, '2026-11-10', deposit: {'role': 'asked', 'for': 'goods'});
        final deposit = _sold('DEP', _tenNovember, [line], abroad: true);
        final net = percent == 0 ? 36000 : 30000;
        expect(_report([deposit], _paid('DEP', 36000, _fiveDecember), _november), ['abroad 2026-11-10 - $net + ${36000 - net} DEP']);
        expect(_report([deposit], _paid('DEP', 36000, _fiveDecember), _december), [
          'money abroad 2026-12-05 36000 of it ${36000 - net} DEP',
        ]);
      });
    }

    test('the file names a deposit by the type of its document, and its credit note by its own', () {
      final xml = frEReport(
        [
          _sold('DEP', _tenNovember, [_asked('goods', 36000, '2026-11-10')], abroad: true),
          _sold('CN', _tenNovember, [_asked('goods', -36000, '2026-11-10')], abroad: true, credits: 'DEP'),
        ],
        start: _november,
        end: DateTime(2026, 11, 30),
        basis: const EReportingBasis(homeCountry: 'FR'),
        dayOf: dueDay,
        reference: ActiveTaxReference.current,
      ).toXml();
      expect(RegExp('<InvoiceTypeCode>([0-9]+)').allMatches(xml).map((m) => m[1]), unorderedEquals(['386', '381']));
      expect(xml, isNot(contains('<Category>')));
    });

    test('the goods themselves stay refused', () {
      final goods = _sold('G', _fiveDecember, [dueLine('goods', 60000, 20, '2026-12-05')], abroad: true);
      expect(_report([goods], const {}, _december), ['open G goods_abroad_unsupported']);
    });
  });

  group('given back', () {
    test('a credited service: the sale on the day of the credit note, the money on the day it was paid back', () {
      final credit = _sold('CN', _tenJanuary, [dueLine('general', -60000, 20, '2026-12-05')], credits: 'S');
      expect(year([credit], _paid('CN', 60000, DateTime(2027, 2, 3))), {
        11: isEmpty,
        12: isEmpty,
        1: ['sale 2027-01-10 TPS1 -50000 + -10000'],
        2: ['money 2027-02-03 -60000 of it -10000'],
      });
    });

    test('credited goods stand on the day of the credit note, not on that of the delivery', () {
      final credit = _sold('CN', _tenJanuary, [dueLine('goods', -60000, 20, '2026-12-05')], credits: 'G');
      expect(year([credit], const {}), {11: isEmpty, 12: isEmpty, 1: ['sale 2027-01-10 TLB1 -50000 + -10000'], 2: isEmpty});
    });

    test('a deposit given back is money that left, on its day, and no sale', () {
      final credit = _sold('CN', _fiveDecember, [_asked('goods', -36000, '2026-11-10')], credits: 'DEP');
      expect(year([credit], _paid('CN', 36000, _tenJanuary)), {
        11: isEmpty,
        12: isEmpty,
        1: ['money 2027-01-10 -36000 of it -6000'],
        2: isEmpty,
      });
    });
  });

  group('goods and services in one invoice', () {
    final lines = [dueLine('goods', 60000, 20, '2026-11-28'), dueLine('general', 24000, 20, '2026-11-20')];

    test('the goods on their day, the services on that of the invoice', () {
      expect(year([_sold('B', _fiveDecember, lines)], const {}), {
        11: ['sale 2026-11-28 TLB1 50000 + 10000'],
        12: ['sale 2026-12-05 TPS1 20000 + 4000'],
        1: isEmpty,
        2: isEmpty,
      });
    });

    test('after a deposit for the goods, and refused as before in the month of its own money', () {
      final deposit = _sold('DEP', _tenNovember, [_asked('goods', 36000, '2026-11-10')]);
      final last = _sold('B', _fiveDecember, [...lines, _off('goods', 36000, '2026-11-10')]);
      expect(year([deposit, last], {..._paid('DEP', 36000, _tenNovember), ..._paid('B', 48000, _tenJanuary)}), {
        11: ['sale 2026-11-28 TLB1 20000 + 4000', 'money 2026-11-10 36000 of it 6000'],
        12: ['sale 2026-12-05 TPS1 20000 + 4000'],
        1: ['open B missing_receipt_allocation'],
        2: isEmpty,
      });
    });

    test('a service of the monthly bill beside goods is listed too', () {
      const desk = InvoiceLine(label: 'Desk', amountCents: 12000, vatPercent: 20, kind: 'desk');
      expect(_report([_sold('B', _fiveDecember, [lines.first, desk])], const {}, _december), ['sale 2026-12-05 TPS1 10000 + 2000']);
    });
  });

  test('a delivery charge follows its goods, also when a deposit is taken off', () {
    final last = _sold('F', _fiveDecember, [
      dueLine('goods', 120000, 20, '2026-11-28'),
      dueLine('general', 1200, 20, '2026-12-05', charge: {'code': 'PORT', 'with': 'goods'}),
      _off('goods', 36000, '2026-11-10'),
    ]);
    expect(_report([last], const {}, _november), ['sale 2026-11-28 TLB1 71000 + 14200']);
    expect(_report([last], const {}, _december), isEmpty);
  });

  test('a seller who chose invoices: the sales as before and no money', () {
    final service = _sold('S', _fiveDecember, [dueLine('general', 60000, 20, '2026-12-05')], legal: byInvoices);
    final goods = _sold('G', _fiveDecember, [dueLine('goods', 60000, 20, '2026-12-05')], legal: byInvoices);
    final paid = {..._paid('S', 60000, _tenJanuary), ..._paid('G', 60000, _tenJanuary)};
    expect(year([service, goods], paid, onReceipts: false), {
      11: isEmpty,
      12: ['sale 2026-12-05 TPS1 50000 + 10000', 'sale 2026-12-05 TLB1 50000 + 10000'],
      1: isEmpty,
      2: isEmpty,
    });
  });

  for (final (asked, first, last) in [
    ('goods', 'money 2026-11-10 36000 of it 6000', 'TLB1'),
    ('service', 'sale 2026-11-10 TPS1 30000 + 6000', 'TPS1'),
  ]) {
    test('a deposit for ${asked == 'goods' ? 'goods' : 'a service'} of a seller who chose invoices: on its invoice, as the return', () {
      final deposit = _sold('DEP', _tenNovember, [_asked(asked, 36000, '2026-11-10')], legal: byInvoices);
      final rest = _sold('F', _fiveDecember, [
        dueLine(asked == 'goods' ? 'goods' : 'general', 120000, 20, '2026-12-05'),
        _off(asked, 36000, '2026-11-10'),
      ], legal: byInvoices);
      expect(year([deposit, rest], {..._paid('DEP', 36000, _fiveDecember), ..._paid('F', 84000, _tenJanuary)}, onReceipts: false), {
        11: [first],
        12: ['sale 2026-12-05 $last 70000 + 14000'],
        1: isEmpty,
        2: isEmpty,
      });
    });
  }

  test('a voided invoice is no sale', () {
    final goods = _sold('G', _fiveDecember, [dueLine('goods', 60000, 20, '2026-12-05')]).copyWith(voidedAt: _tenJanuary);
    expect(_report([goods], const {}, _december), isEmpty);
  });
}
