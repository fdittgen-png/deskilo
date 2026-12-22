// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one part a business is entered in: a customer and a supplier ask for it with the same words in the same order,
// start in the business's own country, require its name and nothing else, and fill it from the EU VAT register alike.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/ui/form_kit.dart';
import 'package:deskilo/core/ui/form_submit_keys.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/presentation/screens/billing_customers_screen.dart';
import 'package:deskilo/features/money/presentation/widgets/suppliers_sheet.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// The widget keyed [key].
Finder _keyed(String key) => find.byKey(ValueKey(key));

/// What the text field keyed [key] holds.
String _text(WidgetTester tester, String key) => tester
    .widget<EditableText>(find.descendant(of: _keyed(key), matching: find.byType(EditableText)))
    .controller
    .text;

/// The labels of the form's text fields, from the top of the form down (and from the left on one line).
List<String> _labels(WidgetTester tester) {
  final fields = find.descendant(of: find.byType(FormSubmitKeys), matching: find.byType(TextField));
  final placed = [
    for (final element in fields.evaluate())
      (
        at: tester.getTopLeft(find.byElementPredicate((e) => e == element)),
        label: (element.widget as TextField).decoration?.labelText ?? '',
      ),
  ]..sort((a, b) => a.at.dy == b.at.dy ? a.at.dx.compareTo(b.at.dx) : a.at.dy.compareTo(b.at.dy));
  return [for (final p in placed) p.label];
}

/// A French business with its customers and suppliers, both empty.
class _World {
  _World({this.vies = true, this.permissions});

  final bool vies;
  final Set<WorkspacePermission>? permissions;
  final customers = FakeBillingCustomerRepository();
  final suppliers = FakeSupplierRepository();

  /// Shows [page] in the business.
  Future<void> pump(WidgetTester tester, Widget page, {Locale? locale}) async {
    final workspace = FakeWorkspaceRepository.withWorkspace(
      featureFlags: {'viesVerification': vies, 'supplyExpenses': true, 'supplyClassification': true},
    );
    workspace.workspaces[0] = workspace.workspaces.first.copyWith(countryCode: 'FR');
    await pumpApp(
      tester,
      page,
      locale: locale,
      size: const Size(900, 1800),
      overrides: [
        ...standardTestOverrides(workspace: workspace),
        billingCustomerRepositoryProvider.overrideWithValue(customers),
        supplierRepositoryProvider.overrideWithValue(suppliers),
        if (permissions case final held?) myPermissionsProvider.overrideWithValue(held),
      ],
    );
    await tester.pumpAndSettle();
  }

  /// Opens the form of a new customer.
  Future<void> newCustomer(WidgetTester tester, {Locale? locale}) async {
    await pump(tester, const BillingCustomersScreen(), locale: locale);
    await tester.tap(_keyed('billing-customer-add'));
    await tester.pumpAndSettle();
  }

  /// Opens the form of a new supplier.
  Future<void> newSupplier(WidgetTester tester, {Locale? locale}) async {
    await pump(
      tester,
      Scaffold(
        body: SingleChildScrollView(child: SuppliersView(workspaceId: 'ws-1', lookupOn: vies)),
      ),
      locale: locale,
    );
    await tester.tap(_keyed('supplier-add'));
    await tester.pumpAndSettle();
  }
}

/// Asks the register for [number] from the open form, whose button is keyed [button].
Future<void> _findByNumber(WidgetTester tester, String button, String number) async {
  await tester.ensureVisible(_keyed(button));
  await tester.tap(_keyed(button));
  await tester.pumpAndSettle();
  await tester.enterText(_keyed('supplier-lookup-identifier'), number);
  await tester.tap(_keyed('supplier-lookup-find'));
  await tester.pumpAndSettle();
}

void main() {
  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('customer and supplier ask for a business with the same words in the same order, in '
        '${locale.languageCode}', (tester) async {
      final l10n = await AppLocalizations.delegate.load(locale);
      final shared = [
        l10n.billingCustomerVatId,
        l10n.billingCustomerCompany,
        l10n.billingCustomerStreet,
        l10n.personalInfoPostalCode,
        l10n.billingCustomerCity,
        l10n.workspaceCountryLabel,
      ];
      await _World().newCustomer(tester, locale: locale);
      expect(_labels(tester).take(shared.length), shared);

      await tester.pumpWidget(const SizedBox.shrink());
      await _World().newSupplier(tester, locale: locale);
      expect(_labels(tester).take(shared.length), shared);
    });
  }

  testWidgets('a new customer and a new supplier of a French business start in France', (tester) async {
    await _World().newCustomer(tester);
    expect(_text(tester, 'billing-customer-country'), 'France · FR');

    await tester.pumpWidget(const SizedBox.shrink());
    await _World().newSupplier(tester);
    expect(_text(tester, 'supplier-country'), 'France · FR');
  });

  testWidgets('both require the name, and save with nothing but it', (tester) async {
    final world = _World();
    await world.newCustomer(tester);
    await tester.tap(_keyed('billing-customer-save'));
    await tester.pumpAndSettle();
    expect(world.customers.calls, isNot(contains('create')));
    await tester.enterText(_keyed('billing-customer-company'), 'Atelier Lumi');
    await tester.tap(_keyed('billing-customer-save'));
    await tester.pumpAndSettle();
    expect(world.customers.calls, contains('create'));

    await tester.pumpWidget(const SizedBox.shrink());
    await world.newSupplier(tester);
    await tester.tap(_keyed('supplier-save'));
    await tester.pumpAndSettle();
    expect(world.suppliers.suppliers, isEmpty);
    await tester.enterText(_keyed('supplier-name'), 'Papeterie du Port');
    await tester.tap(_keyed('supplier-save'));
    await tester.pumpAndSettle();
    expect(world.suppliers.suppliers.single.countryCode, 'FR');
  });

  testWidgets('a stored customer keeps its own country, an empty one included', (tester) async {
    final world = _World();
    world.customers.seed(
      'ws-1',
      const BillingParty(subjectId: 'c-1', revision: 1, draft: BillingPartyDraft(company: 'Atelier Lumi')),
    );
    await world.pump(tester, const BillingCustomersScreen());
    await tester.tap(find.text('Atelier Lumi'));
    await tester.pumpAndSettle();
    await tester.tap(_keyed('billing-customer-edit'));
    await tester.pumpAndSettle();
    expect(_text(tester, 'billing-customer-country'), '');
  });

  testWidgets('a customer is filled from the register, and what it brought stays editable', (tester) async {
    final world = _World();
    await world.newCustomer(tester);
    await _findByNumber(tester, 'billing-customer-find-vat', 'FR 11 223 344 556');
    expect(_text(tester, 'billing-customer-vat'), 'FR 11 223 344 556');
    expect(_text(tester, 'billing-customer-company'), 'Atelier des Arceaux SAS');
    expect(_text(tester, 'billing-customer-street'), '7 rue des Arceaux');
    expect(find.text('Retrieved from VIES'), findsWidgets);

    await tester.enterText(_keyed('billing-customer-city'), 'Sète');
    await tester.pumpAndSettle();
    expect(find.text('Edited by you'), findsOneWidget);
    await tester.ensureVisible(_keyed('billing-customer-save'));
    await tester.tap(_keyed('billing-customer-save'));
    await tester.pumpAndSettle();
    expect(world.customers.calls, contains('create'));
    expect(find.text('Atelier des Arceaux SAS'), findsOneWidget);
  });

  testWidgets('the register is offered for a customer only where it answers: with the capability and the right', (
    tester,
  ) async {
    await _World(vies: false).newCustomer(tester);
    expect(_keyed('billing-customer-find-vat'), findsNothing);
    expect(_keyed('billing-customer-vat'), findsOneWidget, reason: 'typed by hand');

    await tester.pumpWidget(const SizedBox.shrink());
    await _World(
      permissions: {for (final p in WorkspacePermission.values) if (p != WorkspacePermission.manageBilling) p},
    ).newCustomer(tester);
    expect(_keyed('billing-customer-find-vat'), findsNothing);
  });

  testWidgets('a field counts its characters from nine tenths of its length on', (tester) async {
    final text = TextEditingController();
    addTearDown(text.dispose);
    await pumpApp(tester, Material(child: AppTextField(controller: text, label: 'x', maxLength: 20)));
    expect(find.text('0/20'), findsNothing);
    await tester.enterText(find.byType(TextField), 'a' * 17);
    await tester.pump();
    expect(find.text('17/20'), findsNothing);
    text.text = 'a' * 18;
    await tester.pump();
    expect(find.text('18/20'), findsOneWidget, reason: 'also when the text is not typed');
    text.text = 'a';
    await tester.pump();
    expect(find.text('1/20'), findsNothing);
  });
}
