// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3627 — the Invoices face at the desk: my invoices as a records table, the
// total per currency under it; the phone keeps its list. #4856 -- the Payments
// face shows what is owed and how to pay it beside its table.
import 'package:deskilo/core/time/business_day.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/dunning.dart';
import 'package:deskilo/features/money/domain/money_face.dart';
import 'package:deskilo/features/money/presentation/widgets/my_credits_table.dart';
import 'package:deskilo/features/money/presentation/widgets/usage_face.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/screens/money_faces.dart';

void main() {
  testWidgets('at the desk my invoices are a table with their total; on a '
      'phone the list stays', (tester) async {
    final money = DemoMoney();
    final id = await openInvoice(money);
    final number = money.invoices.firstWhere((i) => i.id == id).number;

    await pumpFaces(tester, money: money, size: const Size(1440, 1000));
    await face(tester, MoneyFace.invoices);
    expect(find.text(number), findsOneWidget);
    expect(find.byKey(const ValueKey('records-total-EUR')), findsOneWidget);
    expect(find.byKey(ValueKey('my-invoice-$id')), findsNothing);
  });

  testWidgets('on a phone the Invoices face keeps its list', (tester) async {
    final money = DemoMoney();
    final id = await openInvoice(money);
    await pumpFaces(tester, money: money, size: const Size(390, 1400));
    await face(tester, MoneyFace.invoices);
    expect(find.byKey(ValueKey('my-invoice-$id')), findsOneWidget);
    expect(find.byKey(const ValueKey('records-total-EUR')), findsNothing);
  });

  // Both ends of the term are days of the business: at half past midnight there the invoice is late, although the device, on
  // the clock of UTC or west of it, still has the due day, which is fourteen days after the first of January.
  testWidgets('an invoice without a due day of its own is late from the day of the business', (tester) async {
    final money = DemoMoney();
    final id = await openInvoice(money);
    final i = money.invoices.indexWhere((x) => x.id == id);
    money.invoices[i] = money.invoices[i].copyWith(
      issuedAt: onBusinessClock(DateTime.utc(2026, 12, 31, 23, 30), 'Europe/Berlin'),
      dueOn: null,
    );
    await pumpFaces(
      tester,
      money: money,
      size: const Size(390, 1400),
      clock: FixedClock(DateTime.utc(2027, 1, 15, 23, 30)),
    );
    await face(tester, MoneyFace.invoices);
    final row = find.byKey(ValueKey('my-invoice-$id'));
    expect(find.descendant(of: row, matching: find.textContaining('Overdue by 1 day')), findsOneWidget);
    await face(tester, MoneyFace.payments);
    expect(find.byKey(const ValueKey('money-overdue-banner')), findsOneWidget);
  });

  testWidgets('at the desk the Payments face lists my payments and credits '
      'as a table under its actions', (tester) async {
    await pumpFaces(tester, size: const Size(1440, 1000));
    await face(tester, MoneyFace.payments);
    expect(
      find.byKey(const ValueKey('money-face-body-payments')),
      findsOneWidget,
    );
    expect(find.byType(MyCreditsTable), findsOneWidget);
  });

  // #4856 -- the desk shows what the phone shows above its actions: the balance, what is overdue and how to pay.
  Future<void> deskPayments(WidgetTester tester, {required bool online, Size size = const Size(1440, 1000)}) async {
    final money = DemoMoney()..dunningRules = const DunningRules();
    await openInvoice(money, ageDays: 20);
    await pumpFaces(tester, money: money, flags: {'onlinePayments': online}, size: size);
    await face(tester, MoneyFace.payments);
  }

  testWidgets('#4856 at the desk the Payments face shows the balance, what is overdue and how to pay above the table',
      (tester) async {
    await deskPayments(tester, online: true);
    final owed = find.byKey(const ValueKey('money-payments-owed'));
    expect(owed, findsOneWidget);
    expect(find.descendant(of: owed, matching: find.byKey(const ValueKey('money-overdue-banner'))), findsOneWidget);
    expect(find.descendant(of: owed, matching: find.text('Balance')), findsOneWidget);
    expect(find.descendant(of: owed, matching: find.byKey(const Key('pay-online-button'))), findsOneWidget);
    expect(find.byType(MyCreditsTable), findsOneWidget, reason: 'the payments table stays under it');
  });

  testWidgets('#4856 at the desk without online payments there is no Pay online, and the balance is still said',
      (tester) async {
    await deskPayments(tester, online: false);
    expect(find.byKey(const Key('pay-online-button')), findsNothing);
    expect(find.descendant(of: find.byKey(const ValueKey('money-payments-owed')), matching: find.text('Balance')),
        findsOneWidget);
  });

  testWidgets('#4856 on a phone the Payments face keeps its column: no side column', (tester) async {
    await deskPayments(tester, online: true, size: const Size(390, 1400));
    expect(find.byKey(const ValueKey('money-payments-owed')), findsNothing);
    expect(find.byKey(const ValueKey('money-overdue-banner')), findsOneWidget);
  });

  testWidgets('at the desk the Usage face is the month\'s bookings as a '
      'table', (tester) async {
    await pumpFaces(
      tester,
      flags: {WorkspaceFeature.usageRecords.dbKey: true},
      size: const Size(1440, 1000),
    );
    await face(tester, MoneyFace.usage);
    expect(find.byType(UsageTable), findsOneWidget);
  });

  testWidgets('at the desk the Documents face names the month its reports are '
      'made for', (tester) async {
    await pumpFaces(tester, size: const Size(1440, 1000));
    await face(tester, MoneyFace.documents);
    expect(find.byKey(const ValueKey('money-reports-month')), findsOneWidget);
  });
}
