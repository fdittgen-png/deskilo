// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Master data > Customer groups: the groups a business sorts its billing
// customers into. Whoever manages the billing customers adds one, edits its code
// and its name, archives one that is no longer given and takes it back. Whoever
// only reads the customers reads the list.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/master_list_page.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/customer_group.dart';
import '../../providers/billing_customer_providers.dart' show billingCustomersProvider;
import '../../providers/customer_group_providers.dart';
import '../customer_group_words.dart';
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
              onPressed: workspace == null ? null : () => _Editor.open(context, ref, workspace.id, null),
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
    _Editor.changed(ref, workspaceId);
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
      searchText: (g) => '${g.code} ${g.name}',
      onOpen: (g) {
        if (canManage) _Editor.open(context, ref, workspaceId, g);
      },
      empty: Center(child: Text(l10n.customerGroupsEmpty, key: const ValueKey('customer-groups-none'))),
      columns: [
        RecordColumn(
          id: 'code',
          label: l10n.customerGroupCode,
          flex: 2,
          hideable: false,
          sortKey: (g) => g.code.toLowerCase(),
          cell: (_, g) => Text(g.code, overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(
          id: 'name',
          label: l10n.customerGroupName,
          flex: 4,
          hideable: false,
          sortKey: (g) => g.name.toLowerCase(),
          cell: (_, g) => Text(g.name, key: ValueKey('customer-group-open-${g.id}'), overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(id: 'state', label: l10n.masterListState, flex: 2, cell: (_, g) => Text(state(g))),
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

/// The sheet of a group, and reading the lists again after a change.
abstract final class _Editor {
  /// Reads the groups again, and the customers, whose rows name them.
  static void changed(WidgetRef ref, String workspaceId) {
    ref.invalidate(customerGroupsProvider(workspaceId));
    ref.invalidate(billingCustomersProvider(workspaceId));
  }

  /// Opens the sheet of [group], or of a new one (null).
  static Future<void> open(BuildContext context, WidgetRef ref, String workspaceId, CustomerGroup? group) async {
    final l10n = context.l10n;
    final commands = ref.read(customerGroupCommandsProvider);
    final fields = FormControllers({'code': group?.code ?? '', 'name': group?.name ?? ''});
    // one request per content, so a save sent again after a lost answer makes no second group
    final requests = <String, String>{};
    await showScopedFormSheet(
      context,
      (ref) => AppFormSheet(
        title: group == null ? l10n.customerGroupNewTitle : l10n.customerGroupEditTitle,
        submitLabel: l10n.commonSave,
        submitKey: const ValueKey('customer-group-save'),
        onDispose: fields.dispose,
        validate: () => _problems(l10n, fields),
        onSubmit: () async {
          final (code, name) = (fields.text('code'), fields.text('name'));
          final problem = await commands.save(
            workspaceId,
            existing: group,
            code: code,
            name: name,
            requestId: requests.putIfAbsent('$code\n$name', newRequestId),
          );
          changed(ref, workspaceId);
          return problem == null ? null : customerGroupProblemText(l10n, problem);
        },
        builder: (context, refresh) => _widgets(l10n, fields),
      ),
    );
  }

  /// What is wrong with the fields, each under its own.
  static Map<String, String> _problems(AppLocalizations l10n, FormControllers fields) =>
      validateCustomerGroup(code: fields.text('code'), name: fields.text('name'))
          .map((field, problem) => MapEntry(field, customerGroupProblemText(l10n, problem)));

  /// The code and the name.
  static List<Widget> _widgets(AppLocalizations l10n, FormControllers fields) => [
    AppTextField(
      key: const ValueKey('customer-group-code'),
      controller: fields['code'],
      fieldKey: 'code',
      label: l10n.customerGroupCode,
      helper: l10n.customerGroupCodeHint,
      maxLength: CustomerGroupLimits.code,
      autofocus: true,
    ),
    const FormGap(),
    AppTextField(
      key: const ValueKey('customer-group-name'),
      controller: fields['name'],
      fieldKey: 'name',
      label: l10n.customerGroupName,
      maxLength: CustomerGroupLimits.name,
    ),
  ];
}
