// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A new customer or supplier from the code of a business: the code takes the place of the other fields, the record opens
// with its link asked, a code that does not work makes nothing, and what was typed is never lost unasked.
import 'dart:async';

import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_billing_party_links.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/billing_party_link.dart';
import 'package:deskilo/features/money/presentation/screens/billing_customers_screen.dart';
import 'package:deskilo/features/money/presentation/widgets/new_supplier.dart';
import 'package:deskilo/features/money/presentation/widgets/suppliers_sheet.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_workspace_context.dart';

final _day = DateTime.utc(2026, 12, 22);

/// The links asked for the customers.
class _Asked extends FakeBillingPartyLinkRepository {
  _Asked() : super(businesses: const {});

  final List<BillingPartyLink> all = [];

  @override
  Future<List<BillingPartyLink>> linksOf(String workspaceId) async => all;
}

/// Makes a customer or a supplier named Agence Numa from any code; the next request fails with [failure].
class _Codes extends Fake implements BusinessLinkRepository {
  _Codes(this.customers, this.asked);

  final FakeBillingCustomerRepository customers;
  final _Asked asked;
  Exception? failure;
  bool replayed = false;
  final List<(NewLinkedRecordKind, String, String)> requests = [];

  @override
  Future<NewLinkedRecord> newRecord(String workspaceId, NewLinkedRecordKind kind, String code, String requestId) async {
    requests.add((kind, code, requestId));
    if (failure case final error?) throw error;
    var id = 's-numa';
    if (kind == NewLinkedRecordKind.customer) {
      id = await customers.create(
        workspaceId,
        const BillingPartyDraft(company: 'Agence Numa', countryCode: 'FR'),
        requestId: requestId,
      );
      asked.all.add(BillingPartyLink(
        id: 'link-1', subjectId: id, targetWorkspaceId: 'ws-numa', business: 'Agence Numa',
        state: BillingPartyLinkState.requested, requestedAt: _day,
      ));
    }
    return NewLinkedRecord(
      recordId: id, linkId: 'link-1', state: BillingPartyLinkState.requested, name: 'Agence Numa', replayed: replayed,
    );
  }
}

/// No suppliers, and none is saved by typing; it keeps who was linked to whom.
class _Suppliers extends Fake implements SupplierRepository {
  final Map<String, String> linked = {};

  @override
  Future<void> linkToMember(String supplierId, String memberId, {String? expectedPersonId}) async => linked[supplierId] = memberId;

  @override
  Future<List<SupplierPartyMember>> fetchPartyMembers(String workspaceId) async => const [];

  @override
  Future<List<Supplier>> fetchSuppliers(String workspaceId) async => const [];
}

Finder _key(String key) => find.byKey(ValueKey(key));
final _code = _key('new-from-code');

const _typed = 'ABCDE-FGH12';

/// Draws [page] at [width] px, or what [router] opens.
Future<_Codes> _pump(
  WidgetTester tester,
  Widget? page, {
  double width = 390,
  double? textScale,
  GoRouter? router,
  _Suppliers? suppliers,
}) async {
  final customers = FakeBillingCustomerRepository();
  final asked = _Asked();
  final codes = _Codes(customers, asked);
  await pumpApp(
    tester,
    page,
    size: Size(width, 3000), // the whole record, also with large text
    textScale: textScale,
    router: router,
    overrides: [
      ...standardTestOverrides(),
      testReadyWorkspaceContext(), // the form of a supplier needs the tax settings of the business
      billingCustomerRepositoryProvider.overrideWithValue(customers),
      billingPartyLinkRepositoryProvider.overrideWithValue(asked),
      businessLinkRepositoryProvider.overrideWithValue(codes),
      supplierRepositoryProvider.overrideWithValue(suppliers ?? _Suppliers()),
    ],
  );
  await tester.pumpAndSettle();
  return codes;
}

/// Opens the form of a new customer.
Future<_Codes> _newCustomer(WidgetTester tester, {double width = 390, double? textScale}) async {
  final codes = await _pump(tester, const BillingCustomersScreen(), width: width, textScale: textScale);
  await tester.tap(_key('billing-customer-add'));
  await tester.pumpAndSettle();
  return codes;
}

/// Types [text] in what [field] finds and waits until the form rests.
Future<void> _type(WidgetTester tester, Finder field, String text) async {
  await tester.enterText(field, text);
  await tester.pumpAndSettle();
}

/// Brings the control named [key] into view and presses it.
Future<void> _press(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

void main() {
  final company = _key('billing-customer-company');

  for (final (width, scale) in const [(390.0, 2.0), (768.0, 1.0), (1440.0, 1.0)]) {
    testWidgets('a customer from a code at $width px: the record opens and says that the link waits', (tester) async {
      final codes = await _newCustomer(tester, width: width, textScale: scale);
      expect(company, findsOneWidget);
      await _type(tester, _code, _typed);
      expect(company, findsNothing);
      expect(find.text('Ask for the link'), findsOneWidget);
      await _press(tester, 'billing-customer-save');
      expect(codes.requests.single.$1, NewLinkedRecordKind.customer);
      expect(find.text('Agence Numa is added. The link waits for their answer.'), findsOneWidget);
      expect(_key('billing-customer-title'), findsOneWidget);
      expect(find.textContaining('Waiting for an answer'), findsWidgets);
    });
  }

  testWidgets('clearing the code brings the fields back with what was typed', (tester) async {
    await _newCustomer(tester);
    await tester.enterText(company, 'Typed by hand');
    await _type(tester, _code, _typed);
    expect(company, findsNothing);
    await _type(tester, _code, '');
    expect(find.text('Typed by hand'), findsOneWidget);
    expect(find.text('Ask for the link'), findsNothing);
  });

  testWidgets('a code that does not work says so under the field, and nothing is made', (tester) async {
    final codes = await _newCustomer(tester);
    codes.failure = const BillingPartyLinkRefusal(BillingPartyLinkRefusalKind.unknownBusiness);
    await _type(tester, _code, _typed);
    await _press(tester, 'billing-customer-save');
    expect(find.descendant(of: _code, matching: find.text('This code does not work. Nothing was added.')), findsOneWidget);
    expect(find.text(_typed), findsOneWidget);
    expect(codes.customers.calls, isNot(contains('create')));
  });

  testWidgets('pressed again after a lost answer it is the same request; another code is another one', (tester) async {
    final codes = await _newCustomer(tester);
    codes.failure = TimeoutException('gone');
    await _type(tester, _code, _typed);
    await _press(tester, 'billing-customer-save');
    expect(find.textContaining('nothing is added twice'), findsOneWidget);
    await _press(tester, 'billing-customer-save');
    await _type(tester, _code, 'ZZZZZ-FGH12');
    await _press(tester, 'billing-customer-save');
    final ids = [for (final r in codes.requests) r.$3];
    expect(ids[0], ids[1]);
    expect(ids[2], isNot(ids[0]));
  });

  testWidgets('a business that is already here is said, and its record opens', (tester) async {
    final codes = await _newCustomer(tester);
    codes.replayed = true;
    await _type(tester, _code, _typed);
    await _press(tester, 'billing-customer-save');
    expect(find.text('Agence Numa is already here.'), findsOneWidget);
    expect(_key('billing-customer-title'), findsOneWidget);
  });

  testWidgets('leaving with a typed code asks first', (tester) async {
    await _newCustomer(tester);
    await _type(tester, _code, _typed);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
  });

  testWidgets('a supplier from a code in the list of suppliers: its record opens', (tester) async {
    String? opened;
    await _pump(tester, Scaffold(
      body: SuppliersView(workspaceId: 'ws-1', onOpenPayables: (id) => opened = id),
    ));
    await _press(tester, 'supplier-add');
    await _type(tester, _code, _typed);
    await _press(tester, 'supplier-save');
    expect(opened, 's-numa');
    expect(find.text('Agence Numa is added. The link waits for their answer.'), findsOneWidget);
  });

  testWidgets('a supplier from a code: no other field, and the one made is chosen', (tester) async {
    String? made;
    final codes = await _pump(tester, Scaffold(
      body: WithNewSupplier(
        workspaceId: 'ws-1',
        onMade: (id) => made = id,
        builder: (add) => TextButton(onPressed: add, child: const Text('add')),
      ),
    ));
    await tester.tap(find.text('add'));
    await tester.pumpAndSettle();
    expect(_key('supplier-name'), findsOneWidget);
    await _type(tester, _code, _typed);
    expect(_key('supplier-name'), findsNothing);
    expect(_key('supplier-number'), findsNothing);
    codes.failure = const BillingPartyLinkRefusal(BillingPartyLinkRefusalKind.unknownBusiness);
    await _press(tester, 'supplier-save');
    expect(find.descendant(of: _code, matching: find.text('This code does not work. Nothing was added.')), findsOneWidget);
    expect(made, isNull);
    codes.failure = null;
    await _press(tester, 'supplier-save');
    expect(codes.requests.last.$1, NewLinkedRecordKind.supplier);
    expect(made, 's-numa');
    expect(find.text('Agence Numa is added. The link waits for their answer.'), findsOneWidget);
  });

  for (final here in [false, true]) {
    testWidgets('a supplier from a code, for a person: ${here ? 'one here before is opened, not linked' : 'a new one is linked'}',
        (tester) async {
      final suppliers = _Suppliers();
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => Scaffold(
              body: Consumer(
                builder: (context, ref, _) => TextButton(
                  onPressed: () => unawaited(
                    NewSupplierFlow(ref, workspaceId: 'ws-1').addForPerson(context, personId: 'anna', name: 'Anna Berg'),
                  ),
                  child: const Text('add'),
                ),
              ),
            ),
          ),
          GoRoute(path: '/money/suppliers/:id', builder: (_, state) => Scaffold(body: Text('record ${state.pathParameters['id']}'))),
        ],
      );
      addTearDown(router.dispose);
      final codes = await _pump(tester, null, router: router, suppliers: suppliers);
      codes.replayed = here;
      await tester.tap(find.text('add'));
      await tester.pumpAndSettle();
      await _type(tester, _code, _typed);
      await _press(tester, 'supplier-save');
      expect(suppliers.linked, here ? isEmpty : {'s-numa': 'anna'});
      expect(find.text('record s-numa'), here ? findsOneWidget : findsNothing);
    });
  }
}
