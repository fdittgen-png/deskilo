// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The VAT numbers a customer has in other countries, in its record: added, checked, replaced and removed, each refusal in words, a
// checking service that does not answer told as such, and only read by whoever may not change the customer.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/presentation/widgets/billing_customer_record.dart';
import 'package:deskilo/features/money/presentation/widgets/customer_vat_number_sheet.dart';
import 'package:deskilo/features/money/presentation/widgets/customer_vat_numbers_section.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/help_symbol.dart';
import '../../helpers/pump_app.dart';

const _ws = 'ws-1', _customer = 'c-berlin';
const _title = 'VAT numbers in other countries';

Finder _key(String key) => find.byKey(ValueKey(key));

/// The Demo with a customer whose first VAT number is French.
class _Bench {
  _Bench({String? capacity = 'business', String company = 'Kunde GmbH'}) {
    customers.seed(_ws, BillingParty(
      subjectId: _customer, revision: 1, capacity: capacity,
      draft: BillingPartyDraft(
        company: company, lastName: 'Kunde', countryCode: 'DE', vatId: company.isEmpty ? '' : 'FR12345675001', //
      ),
    ));
  }

  final fixture = DemoFixture.build();
  late final customers = fixture.stores.home.billingCustomers;

  /// Keeps [vatId] and answers its id.
  Future<String> has(String vatId) async =>
      (await customers.vatNumbers.save(_ws, _customer, vatId)).numbers.firstWhere((n) => n.vatId == vatId).id;

  /// Opens the section alone, or the [record] around it.
  Future<void> open(WidgetTester tester, {bool record = false, bool filming = false}) async {
    await tester.binding.setSurfaceSize(const Size(1440, 3200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpApp(
      tester,
      record
          ? Scaffold(
              body: BillingCustomerRecord(
                workspaceId: _ws,
                customer: customers.of(_ws).firstWhere((c) => c.subjectId == _customer),
                link: null, canManage: true, onEdit: () {}, //
              ),
            )
          : const Scaffold(
              body: SingleChildScrollView(
                child: CustomerVatNumbersSection(customer: (workspaceId: _ws, subjectId: _customer), canManage: true),
              ),
            ),
      overrides: [...demoOverrides(fixture), if (filming) recordingPrivacyProvider.overrideWithValue(true)],
    );
    await _still(tester);
  }
}

/// Lets every answer arrive and every sheet open or close.
Future<void> _still(WidgetTester tester) => tester.pumpAndSettle();

/// Taps the control [key] and waits until the page stands still.
Future<void> _press(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key).last);
  await tester.tap(_key(key).last);
  await _still(tester);
}

/// Types [vatId] into the open sheet and saves it.
Future<void> _save(WidgetTester tester, String vatId) async {
  await tester.enterText(
    find.descendant(of: _key('customer-vat-number'), matching: find.byType(EditableText)),
    vatId,
  );
  await _press(tester, 'customer-vat-number-save');
}

void main() {
  testWidgets('a number is added, checked and removed, and the removal asks once', (tester) async {
    final bench = _Bench();
    await bench.open(tester);
    expect(helpSymbol('VAT numbers in other countries', 'user.money.goods-abroad'), findsOneWidget);
    expect(find.text('No VAT number of another country yet.'), findsOneWidget);
    await _press(tester, 'customer-vat-number-add');
    await _save(tester, 'DE100000017');
    expect(_key('customer-vat-number-save'), findsNothing);
    expect(find.text('DE100000017'), findsOneWidget);
    expect(find.text('Germany\nNot checked'), findsOneWidget);
    expect(find.text('Check now'), findsOneWidget);

    final id = (await bench.customers.vatNumbers.numbers(_ws, _customer)).numbers.single.id;
    await _press(tester, 'customer-vat-number-check-$id');
    expect(find.textContaining('Valid · consultation'), findsOneWidget);
    expect(find.text('Check again'), findsOneWidget);

    await _press(tester, 'customer-vat-number-remove-$id');
    expect(find.text('Remove DE100000017?'), findsOneWidget);
    expect(find.textContaining('Invoices already issued keep this number.'), findsOneWidget);
    await _press(tester, 'customer-vat-number-remove-cancel');
    expect(find.text('DE100000017'), findsOneWidget);
    await _press(tester, 'customer-vat-number-remove-$id');
    await _press(tester, 'customer-vat-number-remove-confirm');
    expect(find.text('DE100000017'), findsNothing);
    expect(_key('customer-vat-numbers-none'), findsOneWidget);
  });

  testWidgets('a number the server refuses is explained in the sheet, and what was typed stays', (tester) async {
    await _Bench().open(tester);
    await _press(tester, 'customer-vat-number-add');
    await _save(tester, '100000017');
    expect(find.text('A VAT number begins with the two letters of its country, for example DE123456789.'), findsOneWidget);
    await _save(tester, 'FR99999999999');
    expect(find.text('The customer’s first VAT number is already from this country. Change that one instead.'), findsOneWidget);
    expect(find.text('FR99999999999'), findsOneWidget);
    await _save(tester, 'AT100000114');
    expect(_key('customer-vat-number-save'), findsNothing);
    expect(find.text('AT100000114'), findsOneWidget);
  });

  testWidgets('a service that does not answer is told, and it can be asked again', (tester) async {
    final bench = _Bench();
    final id = await bench.has('BE100000210');
    await bench.open(tester);
    await _press(tester, 'customer-vat-number-check-$id');
    expect(find.textContaining('VIES did not answer'), findsOneWidget);
    expect(find.descendant(of: _key('customer-vat-number-check-$id'), matching: find.text('Check again')), findsOneWidget);
  });

  testWidgets('who may not change the customer reads its numbers; without the check there is no door to it', (tester) async {
    final bench = _Bench();
    await bench.has('DE100000017');
    bench.customers.mayManage = () => false;
    final spaces = bench.fixture.workspaces.workspaces, at = spaces.indexWhere((w) => w.id == _ws);
    spaces[at] = spaces[at].copyWith(
      featureFlags: {...spaces[at].featureFlags, WorkspaceFeature.viesVerification.dbKey: false},
    );
    await bench.open(tester);
    expect(find.text('DE100000017'), findsOneWidget);
    expect(_key('customer-vat-number-add'), findsNothing);
    expect(find.text('Remove'), findsNothing);
    expect(find.text('Check now'), findsNothing);
  });

  testWidgets('a save that got no answer says that the cause is not known, and a removal is taken back by closing it', (tester) async {
    final bench = _Bench();
    bench.customers.vatNumbers.requireInvoices = (_) => throw Exception('no answer');
    await bench.open(tester);
    final page = tester.element(find.byType(CustomerVatNumbersSection));
    final saved = showCustomerVatNumberSheet(page, (workspaceId: _ws, subjectId: _customer));
    await _still(tester);
    await _save(tester, 'DE100000017');
    expect(find.textContaining('The VAT number was not saved.'), findsOneWidget);
    Navigator.of(tester.element(_key('customer-vat-number-save'))).pop();
    await _still(tester);
    expect(await saved, isFalse);

    final removed = confirmVatNumberRemoval(page, 'DE100000017');
    await _still(tester);
    await tester.tapAt(const Offset(4, 4));
    await _still(tester);
    expect(await removed, isFalse);
  });

  testWidgets('a read that failed says so and is tried again', (tester) async {
    final bench = _Bench();
    await bench.has('DE100000017');
    bench.customers.vatNumbers.failReads = Exception('no answer');
    await bench.open(tester);
    expect(find.text('DE100000017'), findsNothing);
    expect(_key('customer-vat-numbers-none'), findsNothing);
    bench.customers.vatNumbers.failReads = null;
    await _press(tester, 'customer-vat-numbers-retry');
    expect(find.text('DE100000017'), findsOneWidget);
  });

  testWidgets('the record of a business shows them, that of a private person does not', (tester) async {
    await _Bench().open(tester, record: true);
    expect(find.text(_title), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await _Bench(capacity: 'consumer', company: '').open(tester, record: true);
    expect(_key('billing-customer-record-$_customer'), findsOneWidget);
    expect(find.text(_title), findsNothing);
  });

  testWidgets('while the app is filmed the number is an invented one and nothing is changed', (tester) async {
    final bench = _Bench();
    await bench.has('DE100000017');
    await bench.open(tester, record: true, filming: true);
    expect(find.text(_title), findsOneWidget);
    expect(find.text('DE100000017'), findsNothing);
    expect(_key('customer-vat-number-add'), findsNothing);
  });
}
