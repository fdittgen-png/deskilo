// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The ways in to a supplier's credit note: what each of them does once the note was recorded, and the way from an order whose
// rejected goods were billed.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../domain/purchase.dart';
import '../../domain/purchase_order.dart';
import '../../providers/purchase_order_providers.dart';
import 'purchases_sheet.dart' show showPurchaseDetail;
import 'supplier_credit_note_form.dart';

/// Records a credit note, for the bill [billId] where one is given, and shows the page of the note: it says who can apply it.
Future<void> recordSupplierCreditNote(BuildContext context, String workspaceId, {String? billId}) async {
  final id = await showSupplierCreditNoteForm(context, workspaceId, billId: billId);
  if (id != null && context.mounted) await showPurchaseDetail(context, workspaceId, id, canDecide: true);
}

/// "Record the credit note" on the page of [order], while an approved bill charges goods of it that were rejected; nothing
/// otherwise. A failed read of the bills is said by the bill's own button beside it.
class PurchaseOrderCreditAction extends ConsumerWidget {
  const PurchaseOrderCreditAction({required this.order, required this.workspaceId, super.key});

  final PurchaseOrder order;
  final String workspaceId;

  /// Whether goods of [order] were rejected at all.
  static bool rejected(PurchaseOrder order) => order.lines.any((l) => l.rejectedQuantity > ExactQuantity.zero);

  /// The first approved bill of [of] that charges more of a rejected line than was accepted, credit notes taken off.
  static String? _overcharged(OrderBills of, UnitStep? step) {
    for (final b in of.bills) {
      if (!b.approved || b.credit || b.withdrawn) continue;
      final match = compareBill(of: of, billCurrency: of.order.currency, proposed: b.lines, billId: b.id, unitStep: step);
      if (match.lines.any((l) => l.line.rejectedQuantity > ExactQuantity.zero && !l.unmatched.isZero)) return b.id;
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final of = ref.watch(orderBillsProvider((workspaceId: workspaceId, orderId: order.id))).value;
    final step = ref.watch(purchaseUnitStepProvider(workspaceId)).value;
    final bill = of == null ? null : _overcharged(of, step);
    if (bill == null) return const SizedBox.shrink();
    return OutlinedButton.icon(
      key: ValueKey('purchase-order-credit-${order.reference}'),
      onPressed: () => recordSupplierCreditNote(context, workspaceId, billId: bill),
      icon: const Icon(Icons.assignment_return_outlined),
      label: Text(context.l10n.supplierCreditNoteRecord),
    );
  }
}
