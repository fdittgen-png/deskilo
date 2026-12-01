// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4367 -- the Demo shop's Saturday on the front counter (the one of the week before the Demo's day), as a visitor
// finds it: the till opened with 150.00, twenty cash sales, 12.40 of oat milk paid out for its bill, counted 1 012.35
// against 1 012.85 (-0.50, a coin dropped), and the day closed. The day report agrees with the receipts the counter's book lists for that Saturday.
import 'package:deskilo/core/demo/data/demo_till_saturday.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/providers/counter_book_providers.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/till_drawer_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_outbox_journeys.dart' show withDemoSession;

void main() {
  test('the Saturday is closed, and its day report agrees with the receipts of that day', () async {
    final facts = await withDemoSession((fixture, outbox, c) async {
      c
        ..listen(currentWorkspaceProvider, (_, _) {})
        ..listen(myMemberProvider, (_, _) {})
        ..listen(myPermissionsProvider, (_, _) {});
      await c.read(currentWorkspaceProvider.future);
      await c.read(myMemberProvider.future);
      expect(
        c.read(myPermissionsProvider),
        contains(WorkspacePermission.viewFinances),
        reason: 'the Demo owner sees the counter finances',
      );
      const ws = 'ws-1';
      final drawer = c.read(tillDrawerPortProvider);
      final closes = await drawer.dayCloses(ws);
      final day = demoSaturdayBefore(fixture.seededAt);
      expect(day.isBefore(fixture.seededAt), isTrue);
      expect(day.weekday, DateTime.saturday);
      final date = day.toIso8601String().substring(0, 10);
      final saturday = closes.firstWhere((d) => d.businessDate == date);
      final report = await drawer.dayReport(ws, dayCloseId: saturday.id);
      final book = await c.read(counterBookPortProvider).book(ws);
      final sold =
          [
            for (final r in book.issued)
              if (r.id.startsWith('demo-receipt-saturday-')) r,
          ]..sort(
            (a, b) => a.number.compareTo(b.number),
          ); // the book lists the newest first
      final milk = await c
          .read(purchaseRepositoryProvider)
          .fetchDetail(ws, kDemoSaturdayMilkBill);
      return (report: report, sold: sold, milk: milk, day: day);
    });
    final report = facts.report;
    final sold = facts.sold;

    expect(sold, hasLength(20));
    expect(report.sessions, hasLength(1));
    final session = report.sessions.single;
    expect(session.till, 'Front counter');
    expect(session.floatMinor, 15000);
    expect(
      session.expectedMinor,
      101285,
      reason: '150.00 + 875.25 of cash sales - 12.40 paid out',
    );
    expect(session.countedMinor, 101235);
    expect(session.differenceMinor, -50);
    expect(session.differenceReason, 'coin_dropped');
    expect(report.differencesMinor, -50);
    expect(report.paidOutMinor, 1240);
    expect(report.paidInMinor, 0);

    // the report's totals are the receipts' totals
    final cash = sold.fold<int>(
      0,
      (a, r) =>
          a +
          r.tenders
              .where((t) => t.kind == 'cash')
              .fold(0, (b, t) => b + t.amountMinor),
    );
    expect(cash, 87525);
    expect(sold.fold<int>(0, (a, r) => a + r.totalMinor), 87525);
    expect(report.salesTotalMinor, cash);
    expect(report.salesByTender, {'cash': cash});
    expect(report.firstReceipt, sold.first.number);
    expect(report.lastReceipt, sold.last.number);
    expect(
      sold.every(
        (r) =>
            r.finalizedAt?.day == facts.day.day &&
            r.tillId == 'demo-till-front',
      ),
      isTrue,
    );

    // the paid-out names the bill of the milk, which was paid in cash for the same 12.40
    expect(facts.milk.summary.state, PurchaseState.approved);
    expect(facts.milk.grossCents, 1240);
  });
}
