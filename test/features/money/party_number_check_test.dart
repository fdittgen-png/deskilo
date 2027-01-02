// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A number that cannot exist is said under its field, in the legal identity, in the form of a customer and in the form of
// a supplier, and saving goes on with it. The numbers are made up (see test/core/parties/french_numbers_test.dart).
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/features/money/presentation/screens/billing_customers_screen.dart';
import 'package:deskilo/features/money/presentation/screens/legal_identity_screen.dart';
import 'package:deskilo/features/money/presentation/widgets/suppliers_sheet.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// The widget keyed [key].
Finder _keyed(String key) => find.byKey(ValueKey(key));

/// A French business with no customer and no supplier.
class _World {
  final customers = FakeBillingCustomerRepository();
  final suppliers = FakeSupplierRepository();
  final workspace = FakeWorkspaceRepository.withWorkspace(
    featureFlags: {'supplyExpenses': true, 'supplyClassification': true},
  );

  /// Shows [page] in the business.
  Future<void> pump(WidgetTester tester, Widget page) async {
    workspace.workspaces[0] = workspace.workspaces.first.copyWith(countryCode: 'FR');
    await pumpApp(
      tester,
      page,
      size: const Size(900, 1800),
      overrides: [
        ...standardTestOverrides(workspace: workspace),
        billingCustomerRepositoryProvider.overrideWithValue(customers),
        supplierRepositoryProvider.overrideWithValue(suppliers),
      ],
    );
    await tester.pumpAndSettle();
  }
}

/// Types [text] into the field keyed [key], and leaves the field unless [stay].
Future<void> _type(WidgetTester tester, String key, String text, {bool stay = false}) async {
  await tester.ensureVisible(_keyed(key));
  await tester.enterText(_keyed(key), text);
  if (!stay) FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();
}

/// Taps the widget keyed [key] and waits until the screen rests.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_keyed(key));
  await tester.tap(_keyed(key));
  await tester.pumpAndSettle();
}

const _digits = 'These digits do not fit together. One of them is probably mistyped.';
const _length = 'A SIREN has 9 digits, a SIRET has 14.';
const _otherSiren = 'This VAT number belongs to another SIREN.';
const _postal = 'A French postal code has 5 digits.';

void main() {
  testWidgets('the legal identity doubts a wrong SIREN, VAT number and postal code, and keeps them', (tester) async {
    final world = _World();
    await world.pump(tester, const LegalIdentityScreen());

    await _type(tester, 'legal-identity-legal-id', '123 456 789');
    expect(find.text(_digits), findsOneWidget);
    await _type(tester, 'legal-identity-legal-id', '123 456 782');
    expect(find.text(_digits), findsNothing);

    await _type(tester, 'legal-identity-vat-id', 'FR14987654324');
    expect(find.text(_otherSiren), findsOneWidget);
    await _type(tester, 'legal-identity-vat-id', 'fr 11 123 456 782');
    expect(find.text(_otherSiren), findsNothing);
    // the VAT number is told again when the SIREN beside it changes
    await _type(tester, 'legal-identity-legal-id', '987654324');
    expect(find.text(_otherSiren), findsOneWidget);

    await _type(tester, 'legal-identity-postal-code', '3412');
    expect(find.text(_postal), findsOneWidget);
    expect(tester.takeException(), isNull);

    await _tap(tester, 'legal-identity-save');
    final saved = world.workspace.workspaces.single;
    expect((saved.legalId, saved.vatId, saved.postalCode), ('987654324', 'fr 11 123 456 782', '3412'));
  });

  testWidgets('a number is not doubted while it is still being typed', (tester) async {
    await _World().pump(tester, const LegalIdentityScreen());
    await _type(tester, 'legal-identity-legal-id', '1234', stay: true);
    expect(find.text(_length), findsNothing);
    await _type(tester, 'legal-identity-legal-id', '1234');
    expect(find.text(_length), findsOneWidget);
  });

  testWidgets('a customer with wrong numbers is doubted and saved; in another country the French rules are silent', (tester) async {
    final world = _World();
    await world.pump(tester, const BillingCustomersScreen());
    await _tap(tester, 'billing-customer-add');
    await _type(tester, 'billing-customer-company', 'Atelier Lumi');
    await _type(tester, 'billing-customer-vat', 'DE12345');
    expect(find.text('A VAT number that starts with DE has another form. Please check it.'), findsOneWidget);
    await _type(tester, 'billing-customer-vat', 'FR11123456782');
    await _type(tester, 'billing-customer-legal-id', '987654324');
    expect(find.text(_otherSiren), findsOneWidget);
    await _type(tester, 'billing-customer-legal-id', '12345678200011');
    expect(find.text(_digits), findsOneWidget);
    await _type(tester, 'billing-customer-postal-code', '3412');
    expect(find.text(_postal), findsOneWidget);

    await _tap(tester, 'billing-customer-save');
    expect(world.customers.calls, contains('create'));
  });

  testWidgets('a supplier is asked through the same fields', (tester) async {
    final world = _World();
    await world.pump(
      tester,
      const Scaffold(body: SingleChildScrollView(child: SuppliersView(workspaceId: 'ws-1'))),
    );
    await _tap(tester, 'supplier-add');
    await _type(tester, 'supplier-name', 'Papeterie Nord');
    await _type(tester, 'supplier-tax-id', 'FR12123456782');
    expect(find.text(_digits), findsOneWidget);
    await _type(tester, 'supplier-tax-id', 'FR11123456782');
    expect(find.text(_digits), findsNothing);
    await _type(tester, 'supplier-postal', '3412');
    expect(find.text(_postal), findsOneWidget);
  });
}
