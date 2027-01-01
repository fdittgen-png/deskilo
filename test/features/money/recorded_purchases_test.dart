// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Purchases and purchase orders while the app is being filmed: a supplier has the one invented name of their own page in
// every order, bill and amount owed; the printed order, its mail and what is saved carry the true ones.
import 'dart:convert';

import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/privacy/recording_privacy.dart';
import 'package:deskilo/features/money/domain/business_payables.dart';
import 'package:deskilo/features/money/domain/business_receivables.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/domain/supplier_payables_page.dart';
import 'package:deskilo/features/money/providers/business_receivables_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/recorded_purchases.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pdf_text.dart';
import '../../helpers/real_async.dart';
import '../../helpers/recording_switch.dart';
import '../../helpers/screens/purchase_orders_app.dart';

const _supplier = 'Papeterie Vraie';
const _address = 'orders@vraie.test';

/// The member the supplier is linked to: the invented name is made from them, as on the supplier's own page.
const _member = 'm7';

/// The invented name every page gives the supplier.
final _invented = recordingName(_member, _supplier);

/// The orders of the demonstration, keeping what an e-mail was sent with.
class _Orders extends FakePurchaseOrderRepository {
  _Orders(FakeSupplierRepository suppliers)
    : super(suppliers: () => suppliers.suppliers, services: () => const <ServiceItem>[], now: () => DateTime(2026, 11, 4));

  /// The order and the mail handed over last.
  (PurchaseOrder, PurchaseOrderMail)? handedOver;

  @override
  Future<PurchaseOrderSend> sendByEmail(String workspaceId, PurchaseOrder order, String attemptId, PurchaseOrderMail mail) {
    handedOver = (order, mail);
    return super.sendByEmail(workspaceId, order, attemptId, mail);
  }
}

/// A supplier with one draft order that can be e-mailed.
Future<(_Orders, FakeSupplierRepository, PurchaseOrder)> _withOrder() async {
  final suppliers = FakeSupplierRepository();
  final id = await suppliers.save('ws', const SupplierDraft(name: _supplier, street: '4 rue Vraie', postalCode: '34000', city: 'Montpellier'));
  suppliers.partyMembers[id] = _member;
  final repo = _Orders(suppliers)
    ..mail = const PurchaseOrderMailSettings(senderEmail: 'a@b.co', hasApiKey: true, revision: 1);
  final order = await repo.save(
    'ws',
    'seed',
    PurchaseOrderDraft(
      supplierId: id,
      recipientEmail: _address,
      note: 'Ask for Vraie at the door',
      lines: const [PurchaseOrderLineDraft(description: 'Paper towels', quantity: 12, unitPriceCents: 150)],
    ),
  );
  return (repo, suppliers, order);
}

/// Opens the order of [repo] from the list while the app is being filmed.
Future<void> _openFilmed(WidgetTester tester, _Orders repo, FakeSupplierRepository suppliers) async {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    purchaseOrdersApp([
      ...standardTestOverrides(),
      recordingSwitch(start: true).override,
      myPermissionsProvider.overrideWithValue({WorkspacePermission.managePurchases, WorkspacePermission.manageBilling}),
      enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.purchases, WorkspaceFeature.purchaseOrders}),
      supplierRepositoryProvider.overrideWithValue(suppliers),
      purchaseOrderRepositoryProvider.overrideWithValue(repo),
      servicesProvider.overrideWith((ref) async => const <ServiceItem>[]),
    ]),
  );
  await _settle(tester);
  await openOrder(tester, repo.orders.single.reference);
}

/// Lets the reads of a page answer.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

/// A claim of the supplier 's1', as the server lists what is owed.
const _claim = PurchaseObligation(
  id: 'o1',
  purchaseId: 'p1',
  creditorKind: CreditorKind.supplier,
  creditorId: 's1',
  creditorName: _supplier,
  amountCents: 900,
  currency: 'EUR',
  appliedCents: 0,
  remainingCents: 900,
);

/// The bill behind [_claim].
const _bill = PurchaseSummary(
  id: 'p1',
  kind: PurchaseKind.bill,
  state: PurchaseState.approved,
  category: 'Paper',
  reference: 'F-77',
  currency: 'EUR',
  supplierId: 's1',
);

/// One bill of the supplier 's1' with what is owed for it.
class _Purchases extends Fake implements PurchaseRepository {
  @override
  Future<PurchaseDetail> fetchDetail(String workspaceId, String purchaseId) async => const PurchaseDetail(
    summary: _bill,
    revision: 1,
    lines: [],
    sources: [],
    obligations: [_claim],
    supplierName: _supplier,
    supplierNumber: 'S-1',
  );

  @override
  Future<List<PayableRow>> fetchPayables(String workspaceId, {CreditorKind? kind}) async => const [
    PayableRow(obligation: _claim, purchase: _bill),
  ];
}

/// The amounts owed to a business, of one customer.
class _Receivables extends Fake implements BusinessReceivablesRepository {
  @override
  Future<ReceivablesPage> page(String workspaceId, String currency, {ReceivableState? state, ReceivablesCursor? after}) async =>
      ReceivablesPage.fromJson(const {
        'rows': [
          {
            'invoice_id': 'i1',
            'number': 'N-1',
            'issued_at': '2026-10-01T00:00:00Z',
            'member_id': 'm3',
            'member_name': 'Jeanne Vraie',
            'currency': 'EUR',
            'total_cents': 100,
            'still_due_cents': 100,
            'awaiting_cents': 0,
            'state': 'to_collect',
          },
        ],
      }, clock: (at) => at);
}

/// What a business owes, to one supplier.
class _Payables extends Fake implements BusinessPayablesRepository {
  @override
  Future<SupplierPayablesPage> payablesPage(
    String workspaceId,
    String currency, {
    String? creditorKind,
    SupplierPayablesCursor? after,
  }) async => const SupplierPayablesPage(rows: [PayableRow(obligation: _claim, purchase: _bill)], next: null);
}

/// The reads of the pages, with the supplier 's1' linked to the member, filmed or not.
ProviderContainer _reads({required bool filming}) {
  final suppliers = FakeSupplierRepository()..partyMembers['s1'] = _member;
  final container = ProviderContainer(
    overrides: [
      recordingSwitch(start: filming).override,
      supplierRepositoryProvider.overrideWithValue(suppliers),
      purchaseRepositoryProvider.overrideWithValue(_Purchases()),
      businessReceivablesRepositoryProvider.overrideWithValue(_Receivables()),
      businessPayablesRepositoryProvider.overrideWithValue(_Payables()),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  testWidgets('the list and the record of an order show the invented supplier only', (tester) async {
    final (repo, suppliers, order) = await _withOrder();
    repo.sends.add(
      PurchaseOrderSend(id: 'lost', orderId: order.id, state: PurchaseOrderSendState.unconfirmed, recipient: _address),
    );
    await _openFilmed(tester, repo, suppliers);
    expect(find.byKey(ValueKey('purchase-order-awaits-${order.reference}')), findsOneWidget);
    expect(find.textContaining('Vraie'), findsNothing);
    expect(find.textContaining('vraie'), findsNothing);
    expect(find.textContaining(_invented), findsWidgets);
    expect(
      find.byKey(ValueKey('purchase-order-edit-${order.reference}')),
      findsNothing,
      reason: 'a form would save what the page shows',
    );
  });

  testWidgets('the mail of an order goes to the true address with the true supplier printed', (tester) async {
    final (repo, suppliers, order) = await _withOrder();
    await _openFilmed(tester, repo, suppliers);
    await tester.tap(find.byKey(ValueKey('purchase-order-email-${order.reference}')));
    // the document reads its fonts from the disk, which the clock of the test does not wait for
    await untilRealAndPumped(tester, () => repo.handedOver != null, what: 'the mail of the order');
    await _settle(tester);
    final (sent, mail) = repo.handedOver!;
    expect((sent.recipientEmail, sent.supplierName), (_address, _supplier));
    final printed = pdfPageLines(base64Decode(mail.pdfBase64)).join('\n');
    // the address block and the note as they were entered, both of which hold the name
    expect(printed, contains('4 rue Vraie'));
    expect(printed, contains('Ask for Vraie at the door'));
    final person = recordingPersonFor(_member);
    for (final invented in [_invented, person.street, person.city, recordingReference('Ask for Vraie at the door')]) {
      expect(printed, isNot(contains(invented)));
    }
    expect(repo.sends.single.recipient, _address);
    expect(find.textContaining('vraie'), findsNothing, reason: 'the message on the page names the invented address');
  });

  testWidgets('an order changed since the page showed it is not mailed', (tester) async {
    final (repo, suppliers, order) = await _withOrder();
    await _openFilmed(tester, repo, suppliers);
    await repo.save(
      'ws',
      'elsewhere',
      PurchaseOrderDraft(
        orderId: order.id,
        expectedRevision: order.revision,
        supplierId: order.supplierId,
        recipientEmail: _address,
        lines: const [PurchaseOrderLineDraft(description: 'Paper towels', quantity: 99, unitPriceCents: 150)],
      ),
    );
    await tester.tap(find.byKey(ValueKey('purchase-order-email-${order.reference}')));
    await _settle(tester);
    expect(repo.handedOver, isNull);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  test('what a supplier owes names an invented supplier while the app is filmed; the rest stays', () {
    const credit = SupplierCredit(
      purchaseId: 'n1', reference: 'AV-1', billId: 'p1', currency: 'EUR', appliedCents: 0, creditId: 'c1', owedCents: 900, leftCents: 700,
      supplierId: 's1', supplierName: _supplier,
    );
    final shown = recordingSupplierCredit(credit, const {'s1': 'm3'});
    expect(shown.supplierName, recordingName('m3', _supplier));
    expect((shown.reference, shown.creditId, shown.owedCents, shown.leftCents, shown.supplierId), ('AV-1', 'c1', 900, 700, 's1'));
  });

  for (final filming in [true, false]) {
    final shown = filming ? _invented : _supplier;
    test('a bill and what is owed for it name the supplier, filming: $filming', () async {
      final reads = _reads(filming: filming);
      final detail = await reads.read(purchaseDetailProvider((workspaceId: 'ws', purchaseId: 'p1')).future);
      expect((detail.supplierName, detail.obligations.single.creditorName), (shown, shown));
      expect((detail.supplierNumber, detail.summary.reference), ('S-1', 'F-77'));
      final owed = await reads.read(payablesProvider('ws').future);
      expect((owed.single.obligation.creditorName, owed.single.obligation.remainingCents), (shown, 900));
    });

    test('the rows of a business name its customers and suppliers, filming: $filming', () async {
      final loader = _reads(filming: filming).read(businessDetailLoaderProvider);
      final owedToUs = await loader.receivables('ws', 'EUR');
      expect(owedToUs.rows.single.memberName, filming ? recordingName('m3', 'Jeanne Vraie') : 'Jeanne Vraie');
      final owed = await loader.payables('ws', 'EUR');
      expect(owed.rows.single.obligation.creditorName, shown);
    });
  }
}
