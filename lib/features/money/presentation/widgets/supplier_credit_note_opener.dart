// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The ways in to a supplier's credit note: what each of them does once the note was recorded, and the way from an order whose
// rejected goods were billed.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../domain/purchase.dart';
import '../../domain/purchase_order.dart';
import '../../domain/purchase_order_receipt.dart';
import '../../providers/purchase_order_providers.dart';
import '../../providers/purchase_providers.dart';
import 'purchases_sheet.dart' show showPurchaseDetail;
import 'supplier_credit_note_form.dart';

/// Records a credit note, for the bill [billId] where one is given, and shows the page of the note: it says who can apply it,
/// or why it was not applied.
Future<void> recordSupplierCreditNote(BuildContext context, String workspaceId, {String? billId}) async {
  final note = await showSupplierCreditNoteForm(context, workspaceId, billId: billId);
  if (note == null || !context.mounted) return;
  await showPurchaseDetail(context, workspaceId, note.id, canDecide: true, notice: note.refusal);
}

/// "Record the credit note" on the page of [order], while an approved bill charges goods of it that were rejected; the way to
/// the draft where one already takes all of them back; nothing otherwise. A failed read of the bills is said by the bill's own button beside it.
class PurchaseOrderCreditAction extends ConsumerWidget {
  const PurchaseOrderCreditAction({required this.order, required this.workspaceId, super.key});

  final PurchaseOrder order;
  final String workspaceId;

  /// Whether goods of [order] were refused and do not come again: only those are credited.
  static bool rejected(PurchaseOrder order) => order.lines.any((l) => l.refusedForGood > ExactQuantity.zero);

  /// The first approved bill of [of] that charges more of a rejected line than was accepted, credit notes taken off.
  static ({String billId, BillComparison match})? _overcharged(OrderBills of, UnitStep? step) {
    for (final b in of.bills) {
      if (!b.approved || b.credit || b.withdrawn) continue;
      final match = compareBill(of: of, billCurrency: of.order.currency, proposed: b.lines, billId: b.id, unitStep: step);
      if (match.lines.any((l) => l.line.refusedForGood > ExactQuantity.zero && l.unmatched > l.line.stillComesAgain)) {
        return (billId: b.id, match: match);
      }
    }
    return null;
  }

  /// The draft note of [bill] when nothing is left to take back beyond the drafts; null when a new note is still needed.
  static String? _coveringDraft(PurchaseDetail? bill, BillComparison match, UnitStep? step) {
    final drafts = bill?.creditNotes.where((n) => !n.applied && !n.withdrawn) ?? const <BillCreditNote>[];
    if (drafts.isEmpty) return null;
    final open = creditableLinesOf(bill!, match: match, unitStep: step).any((l) => !l.start.isZero);
    return open ? null : drafts.last.id;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final of = ref.watch(orderBillsProvider((workspaceId: workspaceId, orderId: order.id))).value;
    final step = ref.watch(purchaseUnitStepProvider(workspaceId)).value;
    final found = of == null ? null : _overcharged(of, step);
    if (found == null) return const SizedBox.shrink();
    final bill = found.billId;
    final read = ref
        .watch(purchaseDetailProvider((workspaceId: workspaceId, purchaseId: bill)))
        .shownRead(keep: ref.watch(keepsShownPeopleProvider));
    if (read.isLoading) return const SizedBox.shrink();
    if (_coveringDraft(read.value, found.match, step) case final draft?) {
      return OutlinedButton.icon(
        key: ValueKey('purchase-order-credit-draft-${order.reference}'),
        onPressed: () => showPurchaseDetail(context, workspaceId, draft, canDecide: true),
        icon: const Icon(Icons.assignment_return_outlined),
        label: Text(context.l10n.supplierCreditNoteOpenDraft),
      );
    }
    return OutlinedButton.icon(
      key: ValueKey('purchase-order-credit-${order.reference}'),
      onPressed: () => recordSupplierCreditNote(context, workspaceId, billId: bill),
      icon: const Icon(Icons.assignment_return_outlined),
      label: Text(context.l10n.supplierCreditNoteRecord),
    );
  }
}
