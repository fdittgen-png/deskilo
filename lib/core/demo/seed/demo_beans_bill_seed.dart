// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4173 -- the Demo's supplier bills for its two beans orders, linked to them the way a bill is (the Demo's order records
// hold the link). The bill of the order that arrived in full charges what arrived and is part-paid by a transfer recorded
// against its payable: it is what the stock's trace follows from a delivery to its bill and its payment, and from the
// bill back to the goods; nothing here is a provider's acceptance or a bank reconciliation. The bill of the order that
// arrived in part stands held (demo_purchase_bills_seed.dart), because it charges the bags that were rejected too.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../../features/money/domain/purchase_order.dart';
import '../../time/calendar_days.dart';
import '../data/purchase_order_repository.dart';
import '../data/purchase_repository.dart';
import '../demo_names.dart';
import 'purchasing/demo_purchase_bills_seed.dart' show demoHeldBeansBillId;
import 'purchasing/demo_purchase_documents.dart' show demoSupplierDateOf;
import 'purchasing/demo_purchasing_domain.dart'; // #4404 the purchases through the Demo's door

const _demoBeansBillId = 'demo-bill-beans';

/// Seeds the bill of the beans order that arrived in full, and links it and the held bill to their orders; nothing for
/// an order the business does not have.
void seedDemoBeansBill(FakePurchaseRepository purchases, FakePurchaseOrderRepository orders, DateTime now) {
  PurchaseOrder? beans(PurchaseOrderState state) => orders.orders
      .where((o) => o.state == state && o.lines.any((l) => l.serviceId == 'demo-item-beans'))
      .firstOrNull;
  final partly = beans(PurchaseOrderState.partlyReceived);
  if (partly != null) orders.billOrders[demoHeldBeansBillId] = partly.id;
  final order = beans(PurchaseOrderState.received);
  if (order == null) return;
  final lines = [for (final l in order.lines) _charged(l)];
  final received = addCalendarDays(now, -8);
  purchases.addApprovedBill(
    PurchaseDetail(
      summary: PurchaseSummary(
        id: _demoBeansBillId,
        kind: PurchaseKind.bill,
        state: PurchaseState.approved,
        category: DemoNames.of(DemoName.coffeeBeans), // #4819
        reference: 'CI-${now.year}-0412',
        currency: orders.currency,
        grossCents: lines.fold(0, (sum, l) => sum + l.grossCents),
        originalDate: demoSupplierDateOf(received), // #4819 dated by its supplier: the billing lag reads it
        receivedOn: received,
        supplierId: order.supplierId,
      ),
      revision: 1,
      lines: lines,
      sources: const [],
      supplierName: order.supplierName,
      dueOn: addCalendarDays(received, 30),
    ),
    order.supplierId,
    payments: [
      SettlementAllocation(
        id: 'demo-beans-payment',
        isReversal: false,
        amountCents: 2000,
        method: 'bank_transfer',
        reference: 'Wire CI-${now.year}-0412 (part)',
        paidOn: addCalendarDays(now, -3),
      ),
    ],
  );
  orders.billOrders[_demoBeansBillId] = order.id;
}

/// The order line [l] as its supplier charges it: all of it, at the ordered price and with the ordered VAT.
PurchaseLine _charged(PurchaseOrderLine l) => PurchaseLine(
  lineNo: l.lineNo,
  description: l.description,
  grossCents: l.netCents + l.vatCents,
  netCents: l.netCents,
  taxCents: l.vatCents,
  taxRatePercent: l.vatRatePercent,
  recoverableTaxCents: l.vatCents,
  recognitionKind: l.serviceId == null ? 'operating' : 'stock',
  serviceId: l.serviceId,
  quantity: l.quantity,
  unit: l.unit,
);
