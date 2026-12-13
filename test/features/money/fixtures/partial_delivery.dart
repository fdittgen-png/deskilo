// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4963 -> #4968 -> #4964 -- one partial-delivery fixture for the match of purchasing: a sent Demo order of one
// line, its deliveries recorded exactly, and the Demo's purchase documents beside it, so a bill linked to the order
// is compared with what arrived.
import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/purchase_order_receipt.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show SupplierDraft;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

final DateTime partialDeliveryDay = DateTime(2026, 12, 11);

/// The Demo order repository, its purchase documents and the supplier the order is to.
typedef PartialDelivery = ({FakePurchaseOrderRepository orders, FakePurchaseRepository bills, String supplierId});

/// A sent order of [quantity] [unit] of [item] (free text when null) at [unitPriceCents] before VAT.
Future<PartialDelivery> sentDemoOrder(
  double quantity, {
  String? item = 'demo-item-beans',
  String unit = 'kg',
  int unitPriceCents = 900,
}) async {
  final suppliers = FakeSupplierRepository();
  final alpha = await suppliers.save('ws-1', const SupplierDraft(name: 'Alpha'));
  final bills = FakePurchaseRepository(actor: () => 'member-2');
  final orders = FakePurchaseOrderRepository(
    suppliers: () => suppliers.suppliers,
    services: () => const [],
    now: () => partialDeliveryDay,
  )..orderBills = bills.orderBills;
  final o = await orders.save(
    'ws-1',
    'seed',
    PurchaseOrderDraft(
      supplierId: alpha,
      lines: [PurchaseOrderLineDraft(serviceId: item, description: 'Goods', quantity: quantity, unit: unit, unitPriceCents: unitPriceCents)],
    ),
  );
  await orders.markSent('ws-1', o.id, o.revision, 'sent');
  return (orders: orders, bills: bills, supplierId: alpha);
}

/// The fixture's one order, as it now stands.
Future<PurchaseOrder> theOrder(PartialDelivery f) async => (await f.orders.fetchOrders('ws-1')).single;

/// Records a delivery of [accepted] of line 1 under [requestId].
Future<PurchaseOrder> deliver(PartialDelivery f, String accepted, {String requestId = 'delivery'}) async => f.orders.recordReceipt(
  'ws-1',
  requestId,
  PurchaseOrderReceiptDraft(order: await theOrder(f), receivedOn: partialDeliveryDay, quantities: {1: ExactQuantity.parse(accepted)}),
);

/// A supplier bill (or credit note) [id] of one line charging [quantity] of [item] for [netCents] before VAT,
/// in [state], linked to the fixture's order.
Future<void> billOrder(
  PartialDelivery f,
  String id, {
  required double quantity,
  required int netCents,
  PurchaseState state = PurchaseState.pending,
  ({PurchaseKind kind, String? item, String unit}) line = (kind: PurchaseKind.bill, item: 'demo-item-beans', unit: 'kg'),
}) async {
  f.bills.add(
    PurchaseDetail(
      summary: PurchaseSummary(
        id: id,
        kind: line.kind,
        state: state,
        category: 'goods',
        reference: 'INV-$id',
        currency: 'EUR',
        supplierId: f.supplierId,
      ),
      revision: 1,
      lines: [
        PurchaseLine(
          lineNo: 1,
          description: 'Goods',
          grossCents: netCents,
          netCents: netCents,
          taxCents: 0,
          serviceId: line.item,
          quantity: quantity,
          unit: line.unit,
        ),
      ],
      sources: const [],
    ),
  );
  f.orders.billOrders[id] = (await theOrder(f)).id;
}
