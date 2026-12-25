// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5203 PR 3 -- "this comes back every month". In the detail of an approved bill recorded from a bank debit (#5201),
// the offer to make it a contract the business pays itself: it opens the form of a recurring cost with the supplier, the amount and the day proposed. The detail is where the
// person reads that bill, whether they come from the purchases or from the debit's "Open the bill". The gate is the
// form's: purchases and scheduled expenses on, managePurchases held; the server decides again on the save.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/workspace_currency.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../domain/business_contract.dart';
import '../../domain/purchase.dart';
import '../../domain/recurring_cost.dart';
import '../../providers/bank_statement_providers.dart';
import '../../providers/expense_schedule_providers.dart';
import 'purchase_bill_period.dart';
import 'recurring_cost_form.dart';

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
    final ws = ref.watch(currentWorkspaceProvider).value; // the form is opened for it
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
            onPressed: () => _open(context, ref, offer, from.bookingDate),
          ),
        ),
      ],
    );
  }

  /// The form of a recurring cost with the offer filled in; once saved, the offer reads the contract and goes. For a
  /// running contract of the supplier the bill is matched to its open period nearest [debitDay] instead.
  Future<void> _open(BuildContext context, WidgetRef ref, BusinessContractDraft offer, DateTime debitDay) =>
      RecurringCostFlow(ref).add(
        context,
        facts: (supplierId: offer.supplierId, title: offer.title, amountCents: offer.amountCents, startsOn: offer.startsOn),
        onMatch: (context, cost) => _match(context, ref, cost, debitDay),
      );

  /// Matches this bill to the open period of [cost] nearest [day]. True once it is matched.
  Future<bool> _match(BuildContext context, WidgetRef ref, RecurringCost cost, DateTime day) async {
    final period = await RecurringCostFlow(ref).openPeriod(context, cost, day);
    if (period == null || !context.mounted) return false;
    final match = ref.read(recurringCostMatchingProvider).matchTo([period]);
    var matched = false;
    final sent = await runGuarded(
      context,
      domain: 'money',
      message: 'the bill was not matched to its period',
      errorText: context.l10n.leaseMatchRefused,
      action: () async => matched = await match(workspaceId, detail.summary.id),
    );
    if (!sent || !context.mounted) return false;
    unawaited(savedTo(ref, const ['expense_schedules']));
    if (matched) {
      AppSnack.success(context, context.l10n.billingSaved);
    } else {
      await tellBillNotMatched(context);
    }
    return matched;
  }
}
