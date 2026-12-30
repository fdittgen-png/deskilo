// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Another page asks my finances for one invoice: they show it with what is still to pay, also a second time while the page is
// kept, and say so when the person can no longer open it.
import 'package:deskilo/core/demo/data/account_activity_repository.dart';
import 'package:deskilo/features/money/domain/finance_overview.dart';
import 'package:deskilo/features/money/presentation/screens/my_finances_screen.dart';
import 'package:deskilo/features/money/providers/asked_invoice_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/screens/my_finances_screen.dart';

final _peek = find.byKey(const ValueKey('finance-invoice-peek'));
final _unreadable = find.byKey(const ValueKey('finances-asked-unreadable'));

/// The invoice of Rose Martin that somebody else looks after: EUR 100, of which EUR 60 paid.
final _billed = FinanceInvoice(
  timezone: 'Europe/Paris',
  id: 'rose',
  workspaceId: 'ws-Atelier',
  workspaceName: 'Atelier',
  number: 'A-7',
  issuedAt: DateTime.utc(2026, 9),
  dueOn: DateTime.utc(2026, 10),
  totalCents: 10000,
  paidCents: 6000,
  stillDueCents: 4000,
  currency: 'EUR',
  state: FinanceState.partiallyPaid,
  billedAs: 'Rose Martin',
);

void main() {
  /// Shows my finances at [size] over what [repo] answers.
  Future<ProviderContainer> pump(WidgetTester tester, FakeAccountActivityRepository repo, {required Size size, double? textScale}) async {
    await pumpApp(
      tester,
      const MyFinancesScreen(workspaceId: 'ws-Atelier'),
      size: size,
      textScale: textScale,
      locale: const Locale('de'),
      overrides: standardTestOverrides(auth: FakeAuthRepository.signedIn(), accountActivity: repo),
    );
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(tester.element(find.byType(MyFinancesScreen)));
  }

  testWidgets('the invoice asked for opens with what is still to pay, and again when asked again', (tester) async {
    final repo = FakeAccountActivityRepository()..financeOverview = FinanceOverview(invoices: [invoice('mine')], billed: [_billed]);
    final container = await pump(tester, repo, size: const Size(390, 1400), textScale: 2);
    expect(_peek, findsNothing);
    for (var n = 0; n < 2; n++) {
      container.read(askedInvoiceProvider.notifier).ask((workspaceId: 'ws-Atelier', invoiceId: 'rose'));
      await tester.pumpAndSettle();
      expect(_peek, findsOneWidget);
      expect(find.descendant(of: _peek, matching: find.text('A-7')), findsOneWidget);
      expect(find.descendant(of: _peek, matching: find.text('Rose Martin')), findsOneWidget);
      expect(find.descendant(of: _peek, matching: find.textContaining(RegExp('40[.,]00'))), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('finance-invoice-peek-close')));
      await tester.pumpAndSettle();
      expect(_peek, findsNothing);
    }
    expect(container.read(askedInvoiceProvider), isNull);
  });

  testWidgets('an invoice the person can no longer open is said, and one they can takes the words away', (tester) async {
    final repo = FakeAccountActivityRepository()..financeOverview = FinanceOverview(billed: [_billed]);
    final container = await pump(tester, repo, size: const Size(1200, 900));
    // the access was taken back while the page stood open
    repo.financeOverview = FinanceOverview(invoices: [invoice('mine')]);
    container.read(askedInvoiceProvider.notifier).ask((workspaceId: 'ws-Atelier', invoiceId: 'rose'));
    await tester.pumpAndSettle();
    expect(_peek, findsNothing);
    expect(_unreadable, findsOneWidget);
    container.read(askedInvoiceProvider.notifier).ask((workspaceId: 'ws-Office A', invoiceId: 'mine'));
    await tester.pumpAndSettle();
    expect(_unreadable, findsNothing);
    expect(_peek, findsOneWidget);
  });
}
