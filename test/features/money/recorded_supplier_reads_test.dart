// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A failed read of the suppliers and of the orders to them while the app is being filmed: the page is given the error
// that happened, and asking again reads both what the page shows and what a document or a mail uses.
import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/privacy/recording_privacy.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/recording_switch.dart';

/// The suppliers, which cannot be read while [failing].
class _Suppliers extends FakeSupplierRepository {
  /// Whether a read fails.
  bool failing = true;

  /// Whether the links to the people of the business cannot be read either.
  bool linksFailing = false;

  @override
  Future<List<Supplier>> fetchSuppliers(String workspaceId) async {
    if (failing) throw StateError('the suppliers are not there');
    return super.fetchSuppliers(workspaceId);
  }

  @override
  Future<List<SupplierPartyMember>> fetchPartyMembers(String workspaceId) async {
    if (linksFailing) throw StateError('the links are not there');
    return super.fetchPartyMembers(workspaceId);
  }
}

/// The orders, one of them, which cannot be read while [failing].
class _Orders extends FakePurchaseOrderRepository {
  _Orders() : super(suppliers: () => const [], services: () => const <ServiceItem>[], now: () => DateTime(2026, 11, 4));

  /// Whether a read fails.
  bool failing = true;

  @override
  Future<List<PurchaseOrder>> fetchOrders(String workspaceId) async {
    if (failing) throw StateError('the orders are not there');
    return const [
      PurchaseOrder(
        id: 'o1',
        reference: 'PO-1',
        supplierId: 's1',
        supplierName: 'Papeterie Vraie',
        state: PurchaseOrderState.draft,
        currency: 'EUR',
        revision: 1,
        lines: [],
      ),
    ];
  }
}

/// The reads of a filmed business; a failed one is not tried again by itself, so that only the person's Retry does.
ProviderContainer _filmed(_Suppliers suppliers, _Orders orders) {
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      recordingSwitch(start: true).override,
      supplierRepositoryProvider.overrideWithValue(suppliers),
      purchaseOrderRepositoryProvider.overrideWithValue(orders),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('the suppliers that cannot be read say what went wrong', () async {
    final container = _filmed(_Suppliers()..linksFailing = true, _Orders());
    final page = container.listen(suppliersProvider('ws'), (_, _) {});
    await pumpEventQueue();
    // an error nobody waited for would fail the test here as well
    expect(page.read().error, isA<StateError>().having((e) => e.message, 'message', 'the suppliers are not there'));
  });

  test('Retry reads the suppliers of the page and the true ones again', () async {
    final suppliers = _Suppliers();
    final id = await suppliers.save('ws', const SupplierDraft(name: 'Papeterie Vraie'));
    final container = _filmed(suppliers, _Orders());
    final page = container.listen(suppliersProvider('ws'), (_, _) {});
    final sent = container.listen(suppliersAsSentProvider('ws'), (_, _) {});
    await pumpEventQueue();
    expect((page.read().hasError, sent.read().hasError), (true, true));

    suppliers.failing = false;
    container.invalidate(suppliersProvider('ws'));
    await pumpEventQueue();
    expect(page.read().requireValue.single.name, recordingName(id, 'Papeterie Vraie'));
    expect(sent.read().hasError, isFalse);
    expect(sent.read().requireValue.single.name, 'Papeterie Vraie');
  });

  test('Retry reads the orders of the page and the true ones again', () async {
    final orders = _Orders();
    final container = _filmed(_Suppliers(), orders);
    final page = container.listen(purchaseOrdersProvider('ws'), (_, _) {});
    final sent = container.listen(purchaseOrdersAsSentProvider('ws'), (_, _) {});
    await pumpEventQueue();
    expect((page.read().hasError, sent.read().hasError), (true, true));

    orders.failing = false;
    container.invalidate(purchaseOrdersProvider('ws'));
    await pumpEventQueue();
    expect(page.read().requireValue.single.supplierName, recordingName('s1', 'Papeterie Vraie'));
    expect(sent.read().hasError, isFalse);
    expect(sent.read().requireValue.single.supplierName, 'Papeterie Vraie');
  });
}
