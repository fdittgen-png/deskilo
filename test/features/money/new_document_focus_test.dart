// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a new document offers when it opens. Where the focus stands when a new quotation or a new order opens through the app's own route: on the customer, the
// first thing it needs, although the page's first text field is further down.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_editor_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_editor_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

const _lumi = BillingParty(
  subjectId: 'c-1',
  revision: 1,
  capacity: 'business',
  draft: BillingPartyDraft(company: 'Atelier Lumi', city: 'Pezenas', countryCode: 'FR'),
);

/// The app opened on [route] for a business under [regime] with two VAT rates.
Future<void> _open(WidgetTester tester, String route, {String regime = 'vat_registered'}) async {
  final workspace = FakeWorkspaceRepository.withWorkspace(
    featureFlags: {for (final f in WorkspaceFeature.values) f.dbKey: true},
  );
  workspace.workspaces[0] = workspace.workspaces[0].copyWith(vatRegime: regime);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(workspace: workspace),
        vatRatesProvider.overrideWith(
          (ref) async => const [
            VatRate(id: 'r-20', label: 'Normal 20 %', percent: 20, isDefault: true),
            VatRate(id: 'r-10', label: 'Reduced 10 %', percent: 10),
          ],
        ),
        billingCustomerRepositoryProvider.overrideWithValue(FakeBillingCustomerRepository()..seed('ws-1', _lumi)),
        // these pages are reached with the customers' feature on
        billingCustomersReadableProvider.overrideWithValue(true),
        customerQuoteRepositoryProvider.overrideWithValue(FakeCustomerQuoteRepository(clock: DateTime.now)),
        customerOrderRepositoryProvider.overrideWithValue(FakeCustomerOrderRepository(clock: DateTime.now)),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push(route));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a line has a rate to pick only while the business charges VAT', (tester) async {
    tester.view.physicalSize = const Size(900, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const rate = ValueKey('standalone-line-0-rate');
    await _open(tester, Routes.moneyQuoteNew);
    expect(find.byKey(rate), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await _open(tester, Routes.moneyQuoteNew, regime: 'not_subject');
    expect(find.byKey(const ValueKey('standalone-line-0-price')), findsOneWidget);
    expect(find.byKey(rate), findsNothing);
  });

  for (final (name, route, page, customer) in [
    ('quotation', Routes.moneyQuoteNew, CustomerQuoteEditorScreen, 'quote-customer'),
    ('order', Routes.moneyOrderNew, CustomerOrderEditorScreen, 'order-customer'),
  ]) {
    for (final size in const [Size(390, 844), Size(1440, 900)]) {
      testWidgets('a new $name at ${size.width.toInt()} opens at its customer', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await _open(tester, route);
        expect(find.byType(page), findsOneWidget);
        expect(Focus.of(tester.element(find.byKey(ValueKey(customer)))).hasFocus, isTrue);
        expect(tester.widgetList<EditableText>(find.byType(EditableText)).where((f) => f.focusNode.hasFocus), isEmpty);
      });
    }
  }
}
