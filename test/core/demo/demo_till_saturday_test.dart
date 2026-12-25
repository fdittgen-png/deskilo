// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4367 -- the Demo shop's Saturday on the front counter (the one of the week before the Demo's day), as a visitor
// finds it: the till opened with 150.00, twenty sales (nineteen in cash, one by card), 12.40 of oat milk paid out for its
// bill, counted 952.14 against 952.64 (-0.50, a coin dropped), and the day closed. The day report agrees with the receipts
// the counter's book lists for that Saturday. #4576 -- two baskets weighed their beans, a supervisor approved one discount
// above the limit and refused another, and a card answer lost at the terminal was read back from its journal: the
// receipts, the money taken and the goods that left each add up on their own, and they agree.
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/demo_till_saturday.dart';
import 'package:deskilo/features/money/domain/counter_book.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/providers/counter_book_providers.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/till_drawer_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_outbox_journeys.dart' show withDemoSession;

void main() {
  // the Demo reads its settings from a file of the app, which needs the binding
  TestWidgetsFlutterBinding.ensureInitialized();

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
      final approvals = (c.read(counterBookPortProvider) as DemoTill).demoApprovalLog;
      return (report: report, sold: sold, milk: milk, day: day, approvals: approvals);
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
      92274,
      reason: '150.00 + 815.04 of cash sales - 12.40 paid out; the card sale is not in the drawer',
    );
    expect(session.countedMinor, 92224);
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
    expect(cash, 78514);
    expect(sold.fold<int>(0, (a, r) => a + r.totalMinor), 82134);
    expect(report.salesTotalMinor, 82134);
    expect(report.salesByTender, {'cash': cash, 'card': 3620});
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

    // #4576 -- three sums from three sets of facts: the receipts, the money taken, the goods that left
    final money = [for (final r in sold) for (final t in r.tenders) if (t.state == 'accepted') t.amountMinor].fold<int>(0, (a, b) => a + b);
    expect(money, sold.fold<int>(0, (a, r) => a + r.totalMinor), reason: 'every receipt is paid, once');
    final goods = <String, int>{};
    for (final r in sold) {
      for (final l in r.lines.where((l) => l.goods)) {
        goods[l.label] = (goods[l.label] ?? 0) + counterQuantityUnits(l.quantity);
      }
    }
    expect(goods, {'Coffee beans': counterQuantityUnits('29.1'), 'Oat milk': counterQuantityUnits('31'), 'Mugs': counterQuantityUnits('3')});

    // two baskets weighed their beans, priced at the kilogram's 24.00
    CounterBookReceipt basket(int n) => sold.firstWhere((r) => r.id == 'demo-receipt-saturday-$n');
    final weighed = [for (final n in const [4, 12]) basket(n).lines.firstWhere((l) => l.label == 'Coffee beans')];
    expect([for (final l in weighed) '${l.quantity} ${l.grossMinor}'], ['0.35 840', '0.75 1800']);

    // a supervisor approved 20 % off the milk of basket 8 and refused it on basket 16, which sold at its price
    expect([for (final a in facts.approvals) '${a.receiptId} ${a.itemId} ${a.percent} ${a.given}'], [
      'demo-receipt-saturday-8 demo-item-milk 20 true',
      'demo-receipt-saturday-16 demo-item-milk 20 false',
    ]);
    expect(basket(8).lines.firstWhere((l) => l.label == 'Oat milk').grossMinor, 3 * 168);
    expect(basket(16).lines.firstWhere((l) => l.label == 'Oat milk').grossMinor, 3 * 210);

    // the card whose answer was lost is accepted, read back from the terminal's journal
    final card = basket(18).tenders.single;
    expect('${card.kind} ${card.state} ${card.amountMinor}', 'card accepted 3620');
    expect(card.providerRef, isNotEmpty);
  });
}
