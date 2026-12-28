// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The day of its own that an invoice freezes for goods changes nothing in the
// French e-reporting: it dates goods by the day on their line already, and
// reports money for services only. A delivery is no money received.
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/application/jurisdiction/installed_vat_filings.dart';
import 'package:deskilo/features/money/domain/fr_ereporting.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fr_ereport.dart';
import 'goods_due_fixture.dart';

/// Who buys: a private person in France, and a business abroad.
const _buyers = {
  'a person': (
    legal: {'buyer_capacity': 'consumer', 'buyer_country': 'FR'},
    party: InvoiceParty(name: 'Ada', country: 'FR'),
  ),
  'a business abroad': (
    legal: {'buyer_capacity': 'business', 'buyer_country': 'BE'},
    party: InvoiceParty(name: 'B', country: 'BE', vatId: 'BE0123456789'),
  ),
};

/// What the invoice of 5 December holds; its goods went out in November.
final _lines = {
  'goods only': [dueLine('goods', 60000, 20, '2026-11-28')],
  'services only': [dueLine('general', 60000, 20, '2026-12-05')],
  'both': [dueLine('goods', 60000, 20, '2026-11-28'), dueLine('general', 60000, 20, '2026-12-05')],
  'a deposit asked for goods': [
    dueLine('goods', 60000, 20, '2026-12-05', deposit: {'role': 'asked', 'for': 'goods'}),
  ],
  'services less a deposit for goods': [
    dueLine('general', 120000, 20, '2026-12-05'),
    dueLine('general', -60000, 20, '2026-11-10', deposit: {'role': 'deducted', 'for': 'goods'}),
  ],
};

/// The money for it: none, or half of it in January.
final _money = {
  'unpaid': const <String, InvoiceMatch>{},
  'paid in January': {
    'i': InvoiceMatch(invoiceId: 'i', paidCents: 30000, resolution: 'under_accepted', matchedAt: DateTime(2027, 1, 10)),
  },
};

/// All that the report of [month] says of [invoice], one text per line of it.
List<String> _report(Invoice invoice, Map<String, InvoiceMatch> paid, DateTime month) {
  final r = frEReport(
    [invoice],
    start: month,
    end: DateTime(month.year, month.month + 1, 0),
    matches: paid,
    basis: EReportingBasis(homeCountry: eReportingCountry),
    dayOf: dueDay,
    reference: ActiveTaxReference.current,
  );
  return [
    for (final t in [...r.b2cTransactions, ...r.internationalTransactions])
      'sale ${isoDay(t.on)} ${t.category} ${t.percent} ${t.netCents} ${t.vatCents} ${t.count} ${t.invoiceNumber}',
    for (final p in [...r.b2cPayments, ...r.internationalPayments])
      'money ${isoDay(p.on)} ${p.percent} ${p.grossCents} ${p.vatCents} ${p.invoiceNumber}',
    for (final u in r.unresolved) 'open ${u.number} ${u.reasons.map((x) => x.code).join(',')}',
  ];
}

void main() {
  setUp(() => WorkspaceTime.install('Europe/Paris'));
  tearDown(WorkspaceTime.reset);

  /// The invoice of [lines] for [buyer], as [legal] dated it.
  Invoice invoice(String lines, String buyer, Map<String, Object?> legal) => dueInvoice(
    'i', DateTime(2026, 12, 5), _lines[lines]!, legal: {...legal, ..._buyers[buyer]!.legal},
  ).copyWith(buyerParty: _buyers[buyer]!.party);

  for (final buyer in _buyers.keys) {
    for (final lines in _lines.keys) {
      for (final MapEntry(key: state, value: paid) in _money.entries) {
        test('$lines, sold to $buyer, $state: the same report with a day for goods as without', () {
          for (final month in [for (var m = 10; m <= 14; m++) DateTime(2026, m)]) {
            expect(
              _report(invoice(lines, buyer, goodsApart), paid, month),
              _report(invoice(lines, buyer, oneRule), paid, month),
              reason: isoDay(month),
            );
          }
        });
      }
    }
  }

  test('goods and services in one invoice: the goods on their day, and nothing asked about money that did not come', () {
    final both = invoice('both', 'a person', goodsApart);
    expect(_report(both, const {}, DateTime(2026, 11)), ['sale 2026-11-28 TLB1 20.0 50000 10000 1 ']);
    expect(_report(both, const {}, DateTime(2026, 12)), ['sale 2026-12-05 TPS1 20.0 50000 10000 1 ']);
  });
}
