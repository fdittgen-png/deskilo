// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A sale to its payment in the Demo: the invoice written for a customer is issued, its page opens, and two presses
// there, Payment received and Save, pay it.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/time/business_day_providers.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_page.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_invoice_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart' show PinnedDayBoundaries;

/// The Demo keeps timers running: a few frames are all a press needs.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 16; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Waits until [done] is true of the page: the Demo's reads are real work, which only real time finishes.
Future<void> _until(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 50 && !done(); i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Finder _k(String key) => find.byKey(ValueKey(key));

/// Presses the control under [key].
Future<void> _press(WidgetTester tester, String key) async {
  await tester.ensureVisible(_k(key));
  await tester.tap(_k(key));
  await _settle(tester);
}

void main() {
  testWidgets('a sale is issued, and two presses on the page that opens pay it', (tester) async {
    tester.view.physicalSize = const Size(1440, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late ProviderContainer container;
    late String customer;
    await tester.runAsync(() async {
      container = ProviderContainer(overrides: [
        ...demoOverrides(DemoFixture.build()),
        dayBoundarySchedulerProvider.overrideWithValue(const PinnedDayBoundaries()),
      ])..listen(currentWorkspaceProvider, (_, _) {});
      final workspace = await container.read(currentWorkspaceProvider.future);
      customer = await container.read(billingCustomerRepositoryProvider).create(
        workspace!.id,
        const BillingPartyDraft(
          company: 'Atelier Plume',
          street: '4 rue des Lilas',
          postalCode: '34000',
          city: 'Montpellier',
          countryCode: 'FR',
        ),
        requestId: 'plume',
      );
      await container.read(workspaceMembersProvider.future);
      await container.read(memberNamesProvider.future);
    });
    addTearDown(container.dispose);
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const StandaloneInvoiceScreen()),
        GoRoute(path: '/invoices/:id', builder: (_, state) => InvoicePage(invoiceId: state.pathParameters['id']!)),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
      ),
    ));
    await _settle(tester);
    await _settle(tester);
    await _press(tester, 'standalone-customer');
    await tester.enterText(_k('customer-pick-search'), 'plume');
    await _settle(tester);
    await _press(tester, 'customer-pick-$customer');
    for (final (field, text) in [('description', 'Consulting'), ('quantity', '1'), ('price', '80')]) {
      await tester.enterText(_k('standalone-line-0-$field'), text);
      await _settle(tester);
    }
    await _press(tester, 'standalone-check');
    await _press(tester, 'standalone-issue');
    final page = tester.widget<InvoicePage>(find.byType(InvoicePage));
    await _until(tester, () => tester.any(_k('invoice-page-receive')));

    await _press(tester, 'invoice-page-receive');
    await _press(tester, 'invoice-payment-save');

    await _until(tester, () => tester.any(find.text('Payment recorded · The invoice is paid')));
    expect(find.text('Payment recorded · The invoice is paid'), findsOneWidget);
    await _until(tester, () => !tester.any(_k('invoice-page-receive')));
    expect(_k('invoice-page-receive'), findsNothing);
    final matches = await tester.runAsync(() => container.read(invoiceMatchesProvider.future));
    expect(matches![page.invoiceId]?.pending, isFalse, reason: 'one payment, booked and matched');
  });
}
