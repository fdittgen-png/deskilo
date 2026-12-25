// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A recurring cost of the business at its address: what it costs and how often, since when, until when, the prices it had,
// and the periods with the bills matched to them.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/workspace_currency.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/record_pane_bar.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../workspace/domain/feature_resolution.dart' show suppliersOpenWith;
import '../../domain/recurring_cost.dart';
import '../../providers/bank_statement_providers.dart';
import '../../providers/expense_schedule_providers.dart';
import '../../providers/premises_lease_providers.dart';
import 'lease_commitments_sheet.dart';
import 'recurring_cost_dialogs.dart';
import 'recurring_cost_texts.dart';
import 'schedule_supplier_field.dart';

/// The page of one recurring cost, alone on a phone or beside the list at the desk.
class RecurringCostRecord extends ConsumerWidget {
  const RecurringCostRecord({required this.costId, this.onClose, super.key});

  /// The contract the address names.
  final String costId;

  /// Set when the record stands beside the list: its close button.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    final read = workspaceId == null ? null : ref.watch(expenseSchedulesProvider(workspaceId));
    final cost = switch (read?.value) {
      final schedules? => recurringCosts(schedules).where((c) => c.id == costId).firstOrNull,
      null => null,
    };
    final title = cost?.title ?? l10n.recurringCostsTitle;
    return Scaffold(
      appBar: switch (onClose) {
        final close? => recordPaneBar(
          context,
          title: title,
          onClose: close,
          closeKey: const ValueKey('recurring-cost-close'),
        ),
        null => pageBar(context, title: title),
      },
      body: switch (read) {
        _ when cost != null => _CostBody(cost: cost),
        AsyncError(:final error) => ReadFailureBanner(
          error: error,
          onRetry: () => ref.invalidate(expenseSchedulesProvider(workspaceId!)),
        ),
        AsyncData() => Center(
          child: Text(l10n.searchRecordUnreadable, key: const ValueKey('search-record-unreadable')),
        ),
        _ => const LoadingView(),
      },
    );
  }
}

/// What the record says and offers once it is read.
class _CostBody extends ConsumerWidget {
  const _CostBody({required this.cost});

  /// The recurring cost shown.
  final RecurringCost cost;

  /// Opens the form [ask] and reads the contract and its periods again once it was saved.
  Future<void> _change(WidgetRef ref, Future<bool> Function() ask) async {
    if (!await ask() || !ref.context.mounted) return;
    ref
      ..invalidate(expenseSchedulesProvider(cost.latest.workspaceId))
      ..invalidate(leaseCommitmentsProvider((workspaceId: cost.latest.workspaceId, leaseId: cost.id)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final dates = format.dates(DateShape.date);
    final text = Theme.of(context).textTheme;
    final runs = cost.state != RecurringCostState.ended;
    final mayCapture = ref.watch(mayCapturePurchasesProvider);
    final features = ref.watch(enabledFeaturesSyncProvider);
    final supplier = scheduleSupplierName(ref, cost.latest.workspaceId, cost.supplierId);
    final next = cost.nextDue;
    final reason = cost.latest.endReason;
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        if (supplier != null)
          ListTile(
            key: const ValueKey('recurring-cost-supplier'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.storefront_outlined),
            title: Text(supplier),
            trailing: suppliersOpenWith(features) ? const Icon(Icons.chevron_right) : null,
            onTap: suppliersOpenWith(features)
                ? () => openRecordFrom(context, '${Routes.moneySuppliers}/${Uri.encodeComponent(cost.supplierId!)}')
                : null,
          ),
        Text(recurringPriceText(l10n, format, cost.next), style: text.titleMedium),
        Text(recurringStateText(l10n, format, cost), key: const ValueKey('recurring-cost-state')),
        Text(l10n.recurringCostSince(dates.format(cost.since))),
        if (next != null) Text(l10n.recurringCostNext(dates.format(next)), key: const ValueKey('recurring-cost-next')),
        if (reason.isNotEmpty) Text(l10n.tillDaySessionReason(reason)),
        if (runs) ...[
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              if (mayCapture && features.contains(WorkspaceFeature.scheduledExpenses))
                FilledButton.tonal(
                  key: const ValueKey('recurring-cost-new-price'),
                  onPressed: () => _change(ref, () => showRecurringPriceSheet(context, cost)),
                  child: Text(l10n.recurringCostNewPrice),
                ),
              if (ref.watch(mayEndBusinessContractsProvider))
                OutlinedButton(
                  key: const ValueKey('recurring-cost-end'),
                  onPressed: () => _change(ref, () => showRecurringEndSheet(context, cost)),
                  child: Text(l10n.recurringCostEnd),
                ),
            ],
          ),
        ],
        if (cost.prices.length > 1) ...[
          const SizedBox(height: AppSpacing.md),
          Text(l10n.recurringCostPrices, style: text.titleSmall),
          for (final price in cost.prices.reversed)
            Text(
              l10n.recurringCostPriceFrom(
                recurringAmountText(format, price.amountCents),
                dates.format(price.startsOn),
              ),
              key: ValueKey('recurring-cost-price-${price.id}'),
            ),
        ],
        const SizedBox(height: AppSpacing.md),
        Text(l10n.leaseCommitments, style: text.titleSmall),
        LeaseCommitmentsView(
          workspaceId: cost.latest.workspaceId,
          leaseId: cost.id,
          currencyCode: WorkspaceCurrency.code,
          canMatch: mayCapture,
          lessorSupplierId: cost.supplierId,
          intro: l10n.businessContractCommitmentsIntro,
          inPage: true,
        ),
      ],
    );
  }
}
