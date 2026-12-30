// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The invoiced months of the Demo hold what was used in them: their invoices state the same lines as their books, so a month
// the Demo shows as paid does not ask for anything again.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/features/money/domain/invoice_balance.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only the two months told below have something that no invoice holds', () async {
    final f = DemoFixture.build(now: DateTime.utc(2026, 11, 2, 10));
    final spaces = <String, DemoMoney>{
      'ws-1': f.money,
      'ws-2': f.secondSpace.money,
      'ws-3': f.london.money,
      'ws-4': f.newYork.money,
      'ws-5': f.zurich.money,
      'ws-6': f.milan.money,
      'ws-7': f.practice.money,
    };
    final beside = <String, int>{};
    for (final MapEntry(key: id, value: money) in spaces.entries) {
      // The youngest months, and one long past.
      final months = {
        for (final i in money.invoices)
          if (i.period case final p? when p.compareTo('2026-08') >= 0 || p == '2025-03') (i.memberId, p),
      };
      expect(months, isNotEmpty, reason: id);
      for (final (member, period) in months) {
        final preview = await money.invoiceQueries.previewInvoice(workspaceId: id, memberId: member, period: period);
        final settlement = settlementOfPeriod(period, member, money.invoices, money.invoiceMatchesStore,
            monthLines: preview.lines);
        if (settlement == null) continue;
        final more = -monthBalanceCents(0, settlement)! - settlement.monthRemainingCents;
        if (more != 0) beside['$id $member $period'] = more;
      }
    }
    expect(beside, {
      // Ada's window seat costs extra, and October's invoices do not state it.
      'ws-1 member-1 2026-10': 1300,
      // Bruno's transfer that waits to be matched with an invoice.
      'ws-1 member-2 2026-10': -5040,
    });
  });
}
