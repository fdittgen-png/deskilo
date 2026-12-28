// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One sale of a French business: goods of 100.00 and their freight of 10.00, delivered in December with a deposit of 30 % paid in
// November, and the rest paid in January. The return, the books and the French sales report date its tax alike;
// 1461_charge_due_with_goods.sql compares the return and the books on the server.
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/book_chart.dart';
import 'package:deskilo/features/money/domain/fr_ereporting.dart';
import 'package:deskilo/features/money/domain/posting_rules.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fr_ereport.dart';
import 'goods_due_fixture.dart';

/// What the server freezes for a French seller and a person in France.
const _legal = {...goodsApart, 'schema': 1, 'buyer_capacity': 'consumer', 'capacity_source': 'member', 'buyer_country': 'FR'};
const _port = {'code': 'PORT', 'with': 'goods'};

final _deposit = dueInvoice('PART', DateTime(2026, 11, 10), legal: _legal, [
  dueLine('goods', 3960, 20, '2026-11-10', deposit: {'role': 'asked', 'for': 'goods', 'charges': 'goods'}),
]);
final _final = dueInvoice('WHOLE', DateTime(2026, 12, 29), legal: _legal, [
  dueLine('goods', 12000, 20, '2026-12-28'),
  dueLine('general', 1200, 20, '2026-12-29', charge: _port),
  dueLine('goods', -3960, 20, '2026-11-10', deposit: {'role': 'deducted', 'for': 'goods', 'charges': 'goods'}),
]);

/// The money: the deposit in November, the rest in January.
final _money = {
  for (final (id, cents, on) in [('PART', 3960, DateTime(2026, 11, 20)), ('WHOLE', 9240, DateTime(2027, 1, 8))])
    id: InvoiceMatch(invoiceId: id, paidCents: cents, resolution: 'exact', matchedAt: on),
};

/// The accounts of the test: each role is an account of its own.
PostingBook _book() => PostingBook(
  issuerSiteId: 'site',
  accounts: [
    for (final r in BookRole.values)
      BookAccount(
        id: r.wire, workspaceId: 'ws', issuerSiteId: 'site', code: r.wire, name: r.wire,
        type: r.type, isPosting: true, origin: AccountOrigin.manual, revision: 1,
      ),
  ],
  mappings: [
    for (final r in BookRole.values)
      BookMapping(
        id: r.wire, workspaceId: 'ws', issuerSiteId: 'site', role: r,
        accountId: r.wire, effectiveFrom: DateTime(2020), revision: 1,
      ),
  ],
);

/// The tax of [invoice] by month in the return.
String _inReturn(Invoice invoice) => byMonth([
  for (final a in vatTaxPointLedger(
    [invoice], matches: _money, basis: VatTaxPointBasis.receipt, reference: ActiveTaxReference.current, dayOf: dueDay,
  )) (a.on, a.vatCents),
]);

/// The tax of [invoice] that is owed by month in the books.
String _inBooks(Invoice invoice) {
  final set = postingsOf(
    invoices: [invoice], matches: _money, book: _book(), groupOf: (t) => '${t.percent}',
    taxPoints: VatTaxPointIndex(vatTaxPointParts(
      [invoice], matches: _money, basis: VatTaxPointBasis.receipt, reference: ActiveTaxReference.current, dayOf: dueDay,
    )),
  );
  expect(set.blockers, isEmpty);
  return byMonth([
    for (final p in set.postings)
      for (final l in p.lines)
        if (l.role == BookRole.vatOutput) (p.date, l.credit.minor - l.debit.minor),
  ]);
}

/// The French sales report of [month] over [invoices].
FrEReport _report(List<Invoice> invoices, DateTime month) => frEReport(
  invoices,
  start: month,
  end: DateTime(month.year, month.month + 1, 0),
  matches: _money,
  basis: const EReportingBasis(homeCountry: 'FR'),
  dayOf: dueDay,
  reference: ActiveTaxReference.current,
);

void main() {
  test('return and books date the goods, their freight and the deposit alike', () {
    expect(_inReturn(_deposit), '2026-11 660');
    expect(_inReturn(_final), '2026-12 1540', reason: '22.00 less the 6.60 of the deposit, and nothing in January');
    expect(_inBooks(_deposit), _inReturn(_deposit));
    expect(_inBooks(_final), _inReturn(_final));
  });

  test('the sales report has the freight with the goods in December and nothing in January', () {
    final december = _report([_final], DateTime(2026, 12));
    expect(december.isComplete, isTrue);
    expect(december.b2cTransactions.map((t) => t.category).toSet(), {'TLB1'});
    expect(december.b2cTransactions.map((t) => (t.on.day, t.netCents)), [(28, 7700)], reason: 'what the invoice states after the 33.00 of the deposit');
    expect(_report([_final], DateTime(2027)).b2cTransactions, isEmpty);
  });
}
