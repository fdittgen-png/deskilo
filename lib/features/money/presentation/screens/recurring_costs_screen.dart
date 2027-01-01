// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The recurring costs of the business (`/money/recurring-costs`): each contract once, the running ones by their next day,
// the ended ones behind a filter; an entry opens beside the list at the desk and over it on a phone.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors_money.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/shortcuts/app_shortcuts.dart';
import '../../../../core/shortcuts/shortcut_scope.dart';
import '../../../../core/storage/pane_width_store.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/page_measures.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../core/ui/kit/list_detail_scaffold.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../domain/recurring_cost.dart';
import '../../providers/bank_statement_providers.dart';
import '../../providers/expense_schedule_providers.dart';
import '../widgets/recurring_cost_form.dart';
import '../widgets/recurring_cost_record.dart';
import '../widgets/recurring_cost_texts.dart';
import '../widgets/schedule_supplier_field.dart';

/// The page "Recurring costs", for whoever manages the purchases.
class RecurringCostsScreen extends ConsumerWidget {
  const RecurringCostsScreen({super.key});

  /// Opens the form of a new one.
  void _add(BuildContext context, WidgetRef ref) => RecurringCostFlow(ref).add(context);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    final mayAdd = workspaceId != null && ref.watch(mayCapturePurchasesProvider);
    return ShortcutScope(
      handlers: {if (mayAdd) AppShortcutId.newRecord: () => _add(context, ref)},
      child: Scaffold(
        appBar: pageBar(
          context,
          title: context.l10n.recurringCostsTitle,
          actions: [
            if (mayAdd)
              pageBarAction(
                key: const ValueKey('recurring-cost-new'),
                label: context.l10n.recurringCostNew,
                onPressed: () => _add(context, ref),
              ),
            HelpDot(context.l10n.recurringCostsTitle, anchor: MoneyHelpAnchor.moneyPurchasesRecurring),
          ],
        ),
        body: workspaceId == null
            ? const SizedBox.shrink()
            : OpenRecord(
                listPath: Routes.moneyRecurringCosts,
                builder: (context, id) => ListDetailScaffold(
                  id: 'recurring-costs',
                  paneStore: ref.watch(paneWidthStoreProvider),
                  list: _CostList(workspaceId: workspaceId, onAdd: mayAdd ? () => _add(context, ref) : null),
                  selected: recordBesideList(context) ? id : null,
                  onClose: () => closeRecord(context, Routes.moneyRecurringCosts),
                  onMove: (id) => moveToRecord(context, Routes.moneyRecurringCosts, id),
                  detail: (context, id) => RecurringCostRecord(
                    key: ValueKey('recurring-cost-record-$id'),
                    costId: id,
                    onClose: () => closeRecord(context, Routes.moneyRecurringCosts),
                  ),
                ),
              ),
      ),
    );
  }
}

/// The contracts as a table at the desk and as cards on a phone.
class _CostList extends ConsumerWidget {
  const _CostList({required this.workspaceId, required this.onAdd});

  /// The business whose costs are listed.
  final String workspaceId;

  /// Opens the form, from the page that has nothing to list yet; null: the person may not enter one.
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final dates = format.dates(DateShape.date);
    final read = ref.watch(expenseSchedulesProvider(workspaceId));
    final schedules = read.value;
    String supplierOf(RecurringCost c) => scheduleSupplierName(ref, workspaceId, c.supplierId) ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: RecordsTable<RecurringCost>(
            tableId: 'recurring-costs',
            rows: recurringCosts(schedules ?? const []), // empty-ok: the table shows loading or failed while it is not read
            state: switch (read) {
              AsyncData() => RecordsState.ready,
              AsyncError() => RecordsState.failed,
              _ => RecordsState.loading,
            },
            error: read.error,
            onRetry: () => ref.invalidate(expenseSchedulesProvider(workspaceId)),
            keyOf: (c) => c.id,
            nameOf: (c) => c.title,
            searchText: (c) => '${supplierOf(c)} ${c.title}',
            onOpen: (c) => openRecord(context, Routes.moneyRecurringCosts, c.id),
            empty: _NothingYet(onAdd: onAdd),
            initialQuery: const RecordsQuery(chip: 'running', sortColumn: 'next'),
            chips: [
              RecordChip(
                id: 'running',
                label: l10n.recurringCostRunning,
                keeps: (c) => c.state != RecurringCostState.ended,
              ),
              RecordChip(
                id: 'ended',
                label: l10n.recurringCostEndedChip,
                keeps: (c) => c.state == RecurringCostState.ended,
              ),
            ],
            columns: [
              RecordColumn(
                id: 'supplier',
                label: l10n.purchaseOrderSupplier,
                rank: 1,
                flex: 3,
                sortKey: supplierOf,
                cell: (_, c) => Text(supplierOf(c), overflow: TextOverflow.ellipsis),
              ),
              RecordColumn(
                id: 'title',
                label: l10n.recurringCostColWhat,
                flex: 3,
                hideable: false,
                sortKey: (c) => c.title,
                cell: (_, c) => Text(c.title, overflow: TextOverflow.ellipsis),
              ),
              RecordColumn(
                id: 'amount',
                label: l10n.moneyAmountLabel,
                kind: RecordColumnKind.number,
                rank: 0,
                flex: 3,
                sortKey: (c) => c.next.amountCents,
                cell: (_, c) => Text(recurringPriceText(l10n, format, c.next), overflow: TextOverflow.ellipsis),
              ),
              RecordColumn(
                id: 'next',
                label: l10n.recurringCostColNext,
                kind: RecordColumnKind.date,
                rank: 2,
                flex: 2,
                sortKey: (c) => c.nextDue ?? DateTime(9999),
                cell: (_, c) => Text(c.nextDue == null ? '' : dates.format(c.nextDue!)),
              ),
              RecordColumn(
                id: 'state',
                label: l10n.invoicingColStatus,
                rank: 0,
                flex: 2,
                staysBeside: false,
                cell: (_, c) => Text(recurringStateText(l10n, format, c), overflow: TextOverflow.ellipsis),
              ),
            ],
            cardBuilder: (context, c) => ListTile(
              key: ValueKey('recurring-cost-${c.id}'),
              title: Text(c.title),
              subtitle: Text(
                [
                  if (supplierOf(c).isNotEmpty) supplierOf(c),
                  recurringPriceText(l10n, format, c.next),
                  if (c.nextDue != null) l10n.recurringCostNext(dates.format(c.nextDue!)),
                  recurringStateText(l10n, format, c),
                ].join('\n'),
              ),
            ),
          ),
        ),
        if (schedules != null && hasRentElsewhere(schedules))
          Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Text(
              l10n.recurringCostsRentElsewhere(l10n.leaseTitle),
              key: const ValueKey('recurring-costs-rent'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    );
  }
}

/// What the page is for, said while it lists nothing, with the button that starts the first one.
class _NothingYet extends StatelessWidget {
  const _NothingYet({required this.onAdd});

  /// Opens the form; null: no button.
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Column(
      key: const ValueKey('recurring-costs-empty'),
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: kMessageColumnWidth),
          child: EmptyState(icon: Icons.event_repeat_outlined, title: context.l10n.recurringCostsIntro),
        ),
        if (onAdd != null)
          FilledButton(
            key: const ValueKey('recurring-cost-first'),
            onPressed: onAdd,
            child: Text(context.l10n.recurringCostNew),
          ),
        const SizedBox(height: AppSpacing.md),
      ],
    ),
  );
}
