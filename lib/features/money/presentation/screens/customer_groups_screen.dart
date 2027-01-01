// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Master data > Customer groups: the groups a business sorts its billing
// customers into. Whoever manages the billing customers adds one, edits its code
// and its name, archives one that is no longer given and takes it back. Whoever
// only reads the customers reads the list.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/kit/master_list_page.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../core/ui/loading_view.dart';
import '../../domain/customer_group.dart';
import '../../providers/customer_group_providers.dart';
import '../customer_group_words.dart';
import '../widgets/customer_group_sheet.dart';
import 'money_view_data.dart';

/// The page of the customer groups.
class CustomerGroupsScreen extends ConsumerWidget {
  const CustomerGroupsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = MoneyViewData.gates(ref).workspace;
    final canManage = MoneyViewData.mayManageBillingCustomers(ref);
    return MasterListPage(
      title: l10n.customerGroupsTitle,
      intro: l10n.customerGroupsSubtitle,
      create: canManage
          ? ListNew(
              key: const ValueKey('customer-group-add'),
              label: l10n.customerGroupAdd,
              onPressed: workspace == null ? null : () => showCustomerGroupSheet(context, workspaceId: workspace.id),
            )
          : null,
      actions: [HelpDot(l10n.customerGroupsTitle, anchor: MoneyHelpAnchor.moneyBillingCustomers)],
      table: workspace == null
          ? const LoadingView()
          : _GroupsTable(workspaceId: workspace.id, canManage: canManage),
    );
  }
}

/// The groups as a table, cards on a phone; a group opens in its sheet for whoever may change it ([canManage]).
class _GroupsTable extends ConsumerWidget {
  const _GroupsTable({required this.workspaceId, required this.canManage});

  final String workspaceId;
  final bool canManage;

  /// Archives [group] or takes it back, and says what the server refused.
  Future<void> _setArchived(BuildContext context, WidgetRef ref, CustomerGroup group) async {
    final problem = await ref
        .read(customerGroupCommandsProvider)
        .setArchived(workspaceId, group, archived: !group.archived);
    if (!context.mounted) return;
    customerGroupsChanged(ref, workspaceId);
    if (problem != null) AppSnack.error(context, customerGroupProblemText(context.l10n, problem));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final read = ref.watch(customerGroupsProvider(workspaceId));
    String state(CustomerGroup g) => g.archived ? l10n.billingCustomerArchivedMark : '';
    List<RecordAction<CustomerGroup>> actions(CustomerGroup g) => [
      if (canManage)
        RecordAction(
          id: g.archived ? 'restore' : 'archive',
          label: g.archived ? l10n.billingCustomerUnarchive : l10n.billingCustomerArchive,
          icon: g.archived ? Icons.unarchive_outlined : Icons.archive_outlined,
          onRun: (row) => _setArchived(context, ref, row),
        ),
    ];
    return RecordsTable<CustomerGroup>(
      tableId: 'customer-groups',
      rows: read.value ?? const [], // empty-ok: a failed read is shown by [state] below, never as an empty list
      state: read.recordsState,
      error: read.error,
      onRetry: () => ref.invalidate(customerGroupsProvider(workspaceId)),
      keyOf: (g) => g.id,
      nameOf: (g) => g.name,
      searchText: (g) => '${g.code} ${g.name}',
      onOpen: (g) {
        if (canManage) unawaited(showCustomerGroupSheet(context, workspaceId: workspaceId, group: g));
      },
      empty: Center(child: Text(l10n.customerGroupsEmpty, key: const ValueKey('customer-groups-none'))),
      columns: [
        RecordColumn(
          id: 'code',
          label: l10n.customerGroupCode,
          flex: 2,
          hideable: false,
          sortKey: (g) => g.code,
          cell: (_, g) => Text(g.code, overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(
          id: 'name',
          label: l10n.customerGroupName,
          flex: 4,
          hideable: false,
          sortKey: (g) => g.name,
          cell: (_, g) => Text(g.name, key: ValueKey('customer-group-open-${g.id}'), overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(id: 'state', label: l10n.masterListState, kind: RecordColumnKind.state, rank: 0, flex: 2, cell: (_, g) => Text(state(g))),
      ],
      rowActions: actions,
      cardBuilder: (context, g) => RecordCard<CustomerGroup>(
        key: ValueKey('customer-group-open-${g.id}'),
        row: g,
        title: g.name,
        subtitle: [g.code, if (g.archived) state(g)].join(' · '),
        actions: actions(g),
        keyOf: (a) => ValueKey('customer-group-${a.id}-${g.id}'),
      ),
    );
  }
}
