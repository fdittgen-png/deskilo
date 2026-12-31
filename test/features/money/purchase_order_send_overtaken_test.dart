// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An order whose e-mail met another change on the server: the function answers
// 409 with the database's code for it. Nothing was sent, no earlier e-mail
// waits for a decision, and the person can send again; the app itself never
// repeats the send.
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/features/money/data/supabase_purchase_order_repository.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException;

import '../../helpers/mock_providers.dart';
import '../../helpers/real_async.dart';
import '../../helpers/screens/purchase_orders_app.dart';

/// The function's answer to the call that lost when two met in the database.
const _overtaken = FunctionException(
  status: 409,
  details: {'error': 'refused', 'code': PgCode.serializationFailure},
);

/// The orders of the demonstration, whose first e-mail meets another change.
class _Orders extends FakePurchaseOrderRepository {
  _Orders(FakeSupplierRepository suppliers)
    : super(suppliers: () => suppliers.suppliers, services: () => const <ServiceItem>[], now: () => DateTime(2026, 11, 4));

  /// The attempts asked for, in their order.
  final attempts = <String>[];

  @override
  Future<PurchaseOrderSend> sendByEmail(String workspaceId, PurchaseOrder order, String attemptId, PurchaseOrderMail mail) async {
    attempts.add(attemptId);
    if (attempts.length == 1) {
      return Future.error(SupabasePurchaseOrderRepository.sendFailureOf(_overtaken), StackTrace.current);
    }
    return super.sendByEmail(workspaceId, order, attemptId, mail);
  }
}

/// Lets the reads of a page answer.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('an e-mail overtaken by another change says so, is not repeated by itself, and leaves at the next press', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final suppliers = FakeSupplierRepository();
    final supplier = await suppliers.save('ws', const SupplierDraft(name: 'Alpha'));
    final repo = _Orders(suppliers)
      ..mail = const PurchaseOrderMailSettings(senderEmail: 'a@space.test', hasApiKey: true, revision: 1);
    final order = await repo.save(
      'ws',
      'seed',
      PurchaseOrderDraft(
        supplierId: supplier,
        recipientEmail: 'orders@alpha.test',
        lines: const [PurchaseOrderLineDraft(description: 'Paper towels', quantity: 12, unitPriceCents: 150)],
      ),
    );
    await tester.pumpWidget(
      purchaseOrdersApp([
        ...standardTestOverrides(),
        myPermissionsProvider.overrideWithValue({WorkspacePermission.managePurchases, WorkspacePermission.manageBilling}),
        enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.purchases, WorkspaceFeature.purchaseOrders}),
        supplierRepositoryProvider.overrideWithValue(suppliers),
        purchaseOrderRepositoryProvider.overrideWithValue(repo),
        servicesProvider.overrideWith((ref) async => const <ServiceItem>[]),
      ]),
    );
    await _settle(tester);
    await openOrder(tester, order.reference);
    final send = find.byKey(ValueKey('purchase-order-email-${order.reference}'));

    await tester.tap(send);
    // the document reads its fonts from the disk, which the clock of the test does not wait for
    await untilRealAndPumped(tester, () => repo.attempts.isNotEmpty, what: 'the first e-mail of the order');
    await _settle(tester);
    expect(find.textContaining('This changed in the meantime.'), findsOneWidget);
    expect(find.textContaining('has no confirmed outcome'), findsNothing, reason: 'no earlier e-mail waits for a decision');
    expect(repo.attempts, hasLength(1), reason: 'a person sends again, never the app by itself');
    expect(repo.sends, isEmpty);
    expect(repo.orders.single.state, PurchaseOrderState.draft);

    await tester.pump(const Duration(seconds: 6)); // the message over the buttons leaves
    await _settle(tester);
    await tester.tap(send);
    await untilRealAndPumped(tester, () => repo.sends.isNotEmpty, what: 'the second e-mail of the order');
    await _settle(tester);
    expect(repo.attempts.toSet(), hasLength(2), reason: 'each press is an attempt of its own');
    expect(repo.sends.single.state, PurchaseOrderSendState.accepted);
    expect(repo.orders.single.state, PurchaseOrderState.sent);
  });
}
