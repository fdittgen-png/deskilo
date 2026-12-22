// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3307 — each purchasing space's orders to its suppliers: one received
// last month in two deliveries, one partly received, one sent and awaited,
// one draft being prepared, and one cancelled, so the list, the print, the
// edit, a delivery and the cancellation can all be tried. Sending stays in
// the Demo: nothing is e-mailed. #4968: the partly received order's delivery
// rejected four bags of beans, torn, which are not received nor charged.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;

import '../../../features/money/domain/purchase_order.dart';
import '../../../features/money/domain/purchase_order_receipt.dart';
import '../../time/calendar_days.dart';
import '../data/purchase_order_repository.dart';
import '../data/supplier_repository.dart';
import '../demo_names.dart';

/// The Demo shop's own items, by order number (the shop keeps them in stock).
const _shopItem = {3: 'demo-item-mugs', 5: 'demo-item-beans'};
Map<int, String> get _shopName => {3: DemoNames.of(DemoName.mugs), 5: DemoNames.of(DemoName.coffeeBeans)}; // #4819
const _shopUnit = {3: 'box', 5: 'kg'};

void seedDemoPurchaseOrders(FakePurchaseOrderRepository orders, DateTime now) {
  final suppliers = [
    for (final s in orders.suppliers())
      if (s.isActive) s,
  ];
  if (suppliers.isEmpty) return;
  // The space e-mails its orders from its own address; the Demo keeps no
  // key and sends nothing.
  orders.mail = const PurchaseOrderMailSettings(
    senderEmail: 'orders@space.example',
    senderName: 'Demo space',
    hasApiKey: true,
    revision: 1,
  );
  final items = orders.services();
  String? item(int i) => items.isEmpty ? null : items[i % items.length].id;
  String name(int i) => items.isEmpty ? '' : items[i % items.length].name;
  PurchaseOrder order(
    int n,
    PurchaseOrderState state,
    DateTime created, {
    required int supplier,
    DateTime? expected,
    DateTime? sent,
    Map<int, int> received = const {},
    int rejected = 0,
    String note = '',
  }) {
    final s = suppliers[supplier % suppliers.length];
    return PurchaseOrder(
      id: 'demo-order-${created.year}-$n',
      reference: '${created.year}-${n.toString().padLeft(4, '0')}',
      supplierId: s.id,
      supplierName: s.name,
      state: state,
      currency: orders.currency,
      revision: 1,
      createdAt: created,
      expectedOn: expected,
      sentAt: sent,
      sentVia: sent == null ? null : 'print',
      cancelledAt: state == PurchaseOrderState.cancelled ? created : null,
      cancelReason: state == PurchaseOrderState.cancelled
          ? 'Ordered twice'
          : '',
      recipientEmail: 'orders@supplier.example',
      note: note,
      lines: [
        PurchaseOrderLine(
          lineNo: 1,
          // #4171 -- the awaited and the partly received orders are for goods
          // the Demo shop keeps in stock, so a delivery can be put away.
          serviceId: _shopItem[n] ?? item(n),
          description: _shopName[n] ?? (name(n).isEmpty ? DemoNames.of(DemoName.coffeeBeans) : name(n)),
          quantity: 40,
          unit: _shopUnit[n] ?? 'piece',
          unitPriceCents: 90,
          vatRatePercent: 20,
          receivedQuantity: _exact(received[1] ?? 0),
          rejectedQuantity: _exact(rejected),
        ),
        PurchaseOrderLine(
          lineNo: 2,
          description: 'Paper towels',
          quantity: 12,
          unit: 'roll',
          unitPriceCents: 150,
          vatRatePercent: 20,
          receivedQuantity: _exact(received[2] ?? 0),
        ),
      ],
    );
  }

  final lastMonth = DateTime(now.year, now.month - 1, 5);
  final thisMonth = DateTime(now.year, now.month);
  orders.orders.addAll([
    order(
      1,
      PurchaseOrderState.received,
      lastMonth,
      supplier: 0,
      expected: addCalendarDays(lastMonth, 7),
      sent: lastMonth,
      received: {1: 40, 2: 12},
    ),
    order(
      2,
      PurchaseOrderState.cancelled,
      addCalendarDays(lastMonth, 2),
      supplier: 1,
    ),
    order(
      3,
      PurchaseOrderState.sent,
      thisMonth,
      supplier: 1,
      expected: addCalendarDays(thisMonth, 10),
      sent: thisMonth,
    ),
    order(
      4,
      PurchaseOrderState.draft,
      thisMonth,
      supplier: 0,
      expected: addCalendarDays(thisMonth, 14),
    ),
    order(
      5,
      PurchaseOrderState.partlyReceived,
      addCalendarDays(lastMonth, 15),
      supplier: 0,
      expected: addCalendarDays(lastMonth, 20),
      note: 'Please deliver before noon',
      sent: addCalendarDays(lastMonth, 15),
      received: {1: 20},
      rejected: 4,
    ),
    // #4819 -- this month's order, delivered in full before its day: the month's delivery figure measures it
    order(6, PurchaseOrderState.received, _sentThisMonth(now), supplier: 0,
        expected: addCalendarDays(now, -6), sent: _sentThisMonth(now), received: {1: 40, 2: 12}),
  ]);
  // What arrived: the first order in two deliveries, the fifth in one.
  PurchaseOrderReceipt receipt(
    int n,
    int order,
    int days,
    Map<int, int> lines, {
    Map<int, ReceiptRejection> rejected = const {},
  }) => PurchaseOrderReceipt(
    id: 'demo-receipt-$n',
    orderId: 'demo-order-${lastMonth.year}-$order',
    receivedOn: lastMonth.add(Duration(days: days)),
    lines: {for (final e in lines.entries) e.key: _exact(e.value)},
    lineIds: {for (final no in lines.keys) no: 'demo-receipt-$n:$no'},
    rejected: rejected,
    note: n == 1 ? 'Towels short by six' : '',
  );
  orders.receipts.add(_deliveredThisMonth(now));
  orders.receipts.addAll([
    receipt(1, 1, 6, {1: 40, 2: 6}),
    receipt(2, 1, 9, {2: 6}),
    receipt(3, 5, 22, {1: 20}, rejected: {1: ReceiptRejection(quantity: _exact(4), reason: 'Bags torn in transit')}),
  ]);
}

/// A whole number of the Demo's goods, exactly (#4963).
ExactQuantity _exact(int n) => ExactQuantity.parse('$n');

// #4954 -- the shop's one purchase-to-sale cycle: its coffee roaster, and one order of beans sent and awaited, so the
// shop's member receives it, puts it on the shelf and sells it at the till, from the same product. No supplier is
// contacted.
/// The shop's coffee roaster.
const _shopRoaster = Supplier(
  id: 'shop-roaster',
  number: '1',
  name: 'Torréfaction du Port (Demo)',
);

/// The order of beans the shop awaits.
const _shopBeansOrderId = 'demo-shop-order-beans';

/// Seeds the roaster and one sent order of 6 kg of beans, awaited the day after [now].
void seedDemoShopOrder(
  FakeSupplierRepository suppliers,
  FakePurchaseOrderRepository orders,
  DateTime now,
) {
  suppliers.suppliers.add(_shopRoaster);
  final sent = addCalendarDays(now, -2);
  orders.orders.add(
    PurchaseOrder(
      id: _shopBeansOrderId,
      reference: '${now.year}-0001',
      supplierId: _shopRoaster.id,
      supplierName: _shopRoaster.name,
      state: PurchaseOrderState.sent,
      currency: orders.currency,
      revision: 1,
      createdAt: sent,
      expectedOn: addCalendarDays(now, 1),
      sentAt: sent,
      sentVia: 'print',
      recipientEmail: 'orders@roaster.example',
      lines: [
        PurchaseOrderLine(
          lineNo: 1,
          serviceId: 'demo-item-beans',
          description: DemoNames.of(DemoName.coffeeBeans),
          quantity: 6,
          unit: 'kg',
          unitPriceCents: 1650,
          vatRatePercent: 5.5,
        ),
      ],
    ),
  );
}

/// #4819 -- the day this month's delivered order was sent.
DateTime _sentThisMonth(DateTime now) => addCalendarDays(now, -11);

/// #4819 -- what arrived of this month's order: all of it, a day before it was expected.
PurchaseOrderReceipt _deliveredThisMonth(DateTime now) => PurchaseOrderReceipt(
  id: 'demo-receipt-4',
  orderId: 'demo-order-${_sentThisMonth(now).year}-6',
  receivedOn: addCalendarDays(now, -7),
  lines: {1: _exact(40), 2: _exact(12)},
  lineIds: const {1: 'demo-receipt-4:1', 2: 'demo-receipt-4:2'},
);
