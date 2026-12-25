// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Me › Finances: what I owe and what I paid across workspaces, my payments
// and my reminders. A member's own documents only; open one goes to its
// workspace.
import 'package:deskilo/core/demo/data/account_activity_repository.dart';
import 'package:deskilo/features/money/domain/finance_overview.dart';
import 'package:deskilo/features/money/presentation/screens/my_finances_screen.dart';
import 'package:deskilo/features/money/providers/finance_overview_provider.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/screens/my_finances_screen.dart' show invoice, show;



void main() {
  test('what remains per currency, and which invoice counts as owed', () {
    final o = FinanceOverview(invoices: [
      invoice('1'),
      invoice('2', state: FinanceState.partiallyPaid, paid: 4000),
      invoice('3', currency: 'CHF', total: 500),
      invoice('4', state: FinanceState.paid),
      invoice('5', state: FinanceState.refunded),
    ]);
    expect(o.outstanding.map((i) => i.id).toSet(), {'1', '2', '3'});
    expect(o.paid.map((i) => i.id).toSet(), {'4', '5'});
    expect(o.owedByCurrency, {'EUR': 16000, 'CHF': 500});
  });

  testWidgets('outstanding leads: the total to pay, the overdue count and '
      'one entry per invoice', (tester) async {
    await show(
      tester,
      FinanceOverview(invoices: [
        invoice('1', due: DateTime(2020)),
        invoice('2', ws: 'Office B', due: DateTime(2099)),
        invoice('9', state: FinanceState.paid),
      ]),
    );
    expect(find.byKey(const ValueKey('finances-summary')), findsOneWidget);
    expect(find.byKey(const ValueKey('finances-overdue')), findsOneWidget);
    expect(find.byKey(const ValueKey('finances-invoice-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('finances-invoice-2')), findsOneWidget);
    // a settled invoice is not on this face
    expect(find.byKey(const ValueKey('finances-invoice-9')), findsNothing);
  });

  testWidgets('nothing owed says so; paid lists the settled ones; reminders '
      'list what was received', (tester) async {
    await show(
      tester,
      FinanceOverview(
        invoices: [invoice('9', state: FinanceState.paid)],
        reminders: [
          FinanceReminder(
            id: 'r1',
            invoiceId: '9',
            invoiceNumber: 'INV-9',
            workspaceName: 'Office A',
            sentAt: DateTime.utc(2026, 9, 20),
            level: 2,
            automatic: true,
          ),
        ],
      ),
    );
    expect(find.byKey(const ValueKey('finances-outstanding-empty')),
        findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('finances-tab-paid')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('finances-invoice-9')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('finances-tab-reminders')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('finances-reminder-r1')), findsOneWidget);
  });

  testWidgets('a failed read offers a retry, never an empty list posing as '
      '"nothing owed"', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: standardTestOverrides(
          auth: FakeAuthRepository.signedIn(),
          accountActivity: FakeAccountActivityRepository()..unavailable = true,
        ),
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MyFinancesScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('finances-retry')), findsOneWidget);
    expect(find.byKey(const ValueKey('finances-outstanding-empty')), findsNothing);
  });

  testWidgets('documents that could not be read again stay, and the failure is said over them', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final activity = FakeAccountActivityRepository()..financeOverview = FinanceOverview(invoices: [invoice('1')]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: standardTestOverrides(auth: FakeAuthRepository.signedIn(), accountActivity: activity),
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MyFinancesScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final entry = find.byKey(const ValueKey('finances-invoice-1')), retry = find.byKey(const ValueKey('finances-retry'));
    expect(entry, findsOneWidget);
    expect(retry, findsNothing);

    activity.unavailable = true;
    ProviderScope.containerOf(tester.element(find.byType(MyFinancesScreen))).invalidate(financeOverviewProvider);
    await tester.pumpAndSettle();
    expect(entry, findsOneWidget);
    expect(retry, findsOneWidget);

    activity.unavailable = false;
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(retry, findsNothing);
    expect(entry, findsOneWidget);
  });
}
