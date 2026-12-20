// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5203 PR 3 -- "this comes back every month". In the detail of an approved bill recorded from a bank debit (#5201),
// the offer to make it a contract the business pays itself: it opens the form of a recurring expense (PR 2) with
// "The business pays the supplier" chosen and the supplier, the amount and the day proposed. The detail is where the
// person reads that bill, whether they come from the purchases or from the debit's "Open the bill". The gate is the
// form's: purchases and scheduled expenses on, managePurchases held; the server decides again on the save.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/workspace_currency.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../domain/business_contract.dart';
import '../../domain/purchase.dart';
import '../../providers/bank_statement_providers.dart';
import '../../providers/expense_schedule_providers.dart';
import 'expense_schedule_create_sheet.dart';
import 'expense_vat_fields.dart';

/// The offer of [detail] to become a contract of the business; nothing when it makes none, or while it is read.
class PurchaseRecurringOffer extends ConsumerWidget {
  const PurchaseRecurringOffer({required this.workspaceId, required this.detail, super.key});

  final String workspaceId;
  final PurchaseDetail detail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final features = ref.watch(enabledFeaturesSyncProvider);
    final s = detail.summary;
    if (!features.contains(WorkspaceFeature.scheduledExpenses) ||
        !features.contains(WorkspaceFeature.bankImport) ||
        !ref.watch(mayCapturePurchasesProvider) ||
        s.kind != PurchaseKind.bill ||
        s.state != PurchaseState.approved) {
      return const SizedBox.shrink();
    }
    final from = ref.watch(purchaseBankLinesProvider((workspaceId: workspaceId, purchaseId: s.id))).value?.from;
    final schedules = ref.watch(expenseSchedulesProvider(workspaceId)).value;
    final ws = ref.watch(currentWorkspaceProvider).value; // the form's VAT regime and country
    if (from == null || schedules == null || ws == null) return const SizedBox.shrink();
    final offer = recurringContractOffer(
      bill: detail,
      debitDay: from.bookingDate,
      schedules: schedules,
      currency: WorkspaceCurrency.code,
    );
    if (offer == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    return Column(
      key: const ValueKey('purchase-recurring'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.purchaseRecurringOfferText, style: Theme.of(context).textTheme.bodySmall),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            key: const ValueKey('purchase-recurring-offer'),
            icon: const Icon(Icons.event_repeat_outlined),
            label: Text(l10n.purchaseRecurringOfferAction),
            onPressed: () => _open(context, ref, offer, (id: ws.id, vatRegime: ws.vatRegime, countryCode: ws.countryCode)),
          ),
        ),
      ],
    );
  }

  /// The form of a recurring expense with the offer filled in; once saved, the offer reads the contract and goes.
  Future<void> _open(BuildContext context, WidgetRef ref, BusinessContractDraft offer, ScheduleTarget target) async {
    final currency = appFormatOf(context).moneyIn(WorkspaceCurrency.code);
    final saved = await whenExpenseVatRead(
      context,
      ref,
      unopened: false,
      () => showCreateExpenseScheduleSheet(
        context,
        ref,
        currency,
        target,
        proposal: offer,
      ),
    );
    if (saved && context.mounted) ref.invalidate(expenseSchedulesProvider(workspaceId));
  }
}
