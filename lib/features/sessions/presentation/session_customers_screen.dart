// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The studio's customers at the desk: a records table of the people the business gives sessions to. The desk reads
// every customer with what they hold and until when, their last visit, their late cancellations and their no-shows; a
// practitioner reads their own clients with the last visit with them. The server decides which (the answer's scope),
// and a column a reader is not given is absent, never empty. The open amount per currency is the finance readers' own:
// it comes from the invoices as receivables, the read the members' table shows, never from the customers' read.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/kit/master_list_page.dart';
import '../../../core/ui/kit/records_table.dart';
import '../../../core/ui/loading_view.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/application/receivables.dart' show openByCustomer;
import '../../money/presentation/invoicing/invoicing_reads.dart' show invoicingReceivablesProvider;
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart' show currentWorkspaceProvider, myPermissionsProvider;
import '../domain/session_desk_customers.dart';
import '../providers/session_desk_customer_providers.dart';

/// Whether a person with [permissions] sees the open amount: the finance readers, as on the members' table.
bool _seesOpenAmount(Set<WorkspacePermission> permissions) =>
    permissions.contains(WorkspacePermission.viewFinances) || permissions.contains(WorkspacePermission.issueInvoices);

/// The studio's customers page: its title, the sentence for the reader's scope, and the table.
class SessionCustomersScreen extends ConsumerWidget {
  const SessionCustomersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    final read = workspaceId == null ? null : ref.watch(deskCustomersProvider(workspaceId));
    final scope = read?.value?.scope;
    return MasterListPage(
      title: l10n.deskCustomersTitle,
      // the sentence follows what the server gave: a practitioner is told the table holds their own clients
      intro: scope == DeskCustomerScope.own ? l10n.deskCustomersOwnIntro : l10n.deskCustomersIntro,
      actions: [HelpDot(l10n.deskCustomersTitle, anchor: HelpAnchor.sessionCustomers)],
      table: workspaceId == null || read == null
          ? const LoadingView()
          : DeskCustomersTable(
              read: read,
              open: _seesOpenAmount(ref.watch(myPermissionsProvider))
                  ? openByCustomer(ref.watch(invoicingReceivablesProvider))
                  : null,
              onRetry: () => ref.invalidate(deskCustomersProvider(workspaceId)),
            ),
    );
  }
}

/// The customers as a records table, cards on a phone. Used by [SessionCustomersScreen]; a widget of its own so the
/// columns can be checked for each scope and each right without the page around it.
class DeskCustomersTable extends ConsumerWidget {
  /// [open] is what each customer owes per currency, or null when the reader may not see it: the column is then absent.
  const DeskCustomersTable({required this.read, required this.open, required this.onRetry, super.key});

  final AsyncValue<DeskCustomers> read;
  final Map<String, Map<String, int>>? open;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = _CustomersView(context.l10n, ref.watch(appFormatProvider), open);
    final desk = read.value?.scope == DeskCustomerScope.all;
    return RecordsTable<DeskCustomer>(
      tableId: 'session-customers',
      rows: read.value?.customers ?? const [], // empty-ok: the table shows loading or failed while it is not read
      state: switch (read) {
        AsyncData() => RecordsState.ready,
        AsyncError() => RecordsState.failed,
        _ => RecordsState.loading,
      },
      error: read.error,
      onRetry: onRetry,
      complete: read.value?.complete ?? true,
      keyOf: (c) => c.memberId,
      searchText: (c) => c.name,
      // the customer opens beside the table with its own pane; until then a row is read where it stands
      onOpen: (_) {},
      empty: Center(child: Text(context.l10n.deskCustomersEmpty, key: const ValueKey('session-customers-empty'))),
      initialQuery: const RecordsQuery(sortColumn: 'name'),
      chips: view.chips(desk: desk),
      columns: view.columns(desk: desk),
      cardBuilder: (context, c) => ListTile(
        key: ValueKey('session-customer-${c.memberId}'),
        title: Text(c.name, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          desk ? '${view.holds(c)} · ${view.visit(c)}' : view.visit(c),
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}

/// The words and columns of the table, for one build.
class _CustomersView {
  _CustomersView(this._l, this._format, this._open);

  final AppLocalizations _l;
  final AppFormat _format;
  final Map<String, Map<String, int>>? _open;

  String _date(DateTime day) => _format.dates(DateShape.date).format(day);

  /// What [c] holds, one line each: a frozen one with the end of its freeze, one awaiting payment said so.
  String holds(DeskCustomer c) {
    final held = c.holdings ?? const <DeskHolding>[];
    if (held.isEmpty) return _l.deskCustomersNothingHeld;
    return [
      for (final h in held)
        switch (h) {
          DeskHolding(pending: true) => _l.deskCustomersPending(h.name),
          DeskHolding(:final frozenUntil?) => _l.deskCustomersFrozenUntil(h.name, _date(frozenUntil)),
          DeskHolding(:final sessionsLeft?) => _l.deskCustomersSessionsLeft(h.name, sessionsLeft),
          _ => h.name,
        },
    ].join('\n');
  }

  String visit(DeskCustomer c) => switch (c.lastVisit) {
    final at? => _date(at),
    null => _l.deskCustomersNeverCame,
  };

  List<RecordChip<DeskCustomer>> chips({required bool desk}) => [
    if (desk)
      RecordChip(
        id: 'holding',
        label: _l.deskCustomersChipHolding,
        keeps: (c) => c.holdings?.isNotEmpty ?? false,
      ),
    if (_open case final open?)
      RecordChip(id: 'open', label: _l.membersChipOpen, keeps: (c) => open[c.memberId]?.isNotEmpty ?? false),
  ];

  /// The columns for the reader: the desk's figures only for the desk scope, the open amount only for a finance reader.
  List<RecordColumn<DeskCustomer>> columns({required bool desk}) => [
    RecordColumn(
      id: 'name',
      label: _l.deskCustomersColName,
      flex: 3,
      hideable: false,
      sortKey: (c) => c.name.toLowerCase(),
      cell: (_, c) => Text(c.name, overflow: TextOverflow.ellipsis),
    ),
    if (desk) ...[
      RecordColumn(id: 'holds', label: _l.deskCustomersColHolds, flex: 3, cell: (_, c) => Text(holds(c))),
      RecordColumn(
        id: 'until',
        label: _l.deskCustomersColUntil,
        flex: 2,
        staysBeside: false,
        // nothing that ends sorts last, as the server orders what a person holds
        sortKey: (c) => c.heldUntil ?? DateTime(9999),
        cell: (_, c) => Text(switch (c.heldUntil) {
          final until? => _date(until),
          null => '',
        }),
      ),
    ],
    RecordColumn(
      id: 'visit',
      label: _l.deskCustomersColVisit,
      flex: 2,
      sortKey: (c) => c.lastVisit ?? DateTime(0),
      cell: (_, c) => Text(visit(c)),
    ),
    if (desk) ...[
      RecordColumn(
        id: 'late',
        label: _l.deskCustomersColLate,
        numeric: true,
        staysBeside: false,
        sortKey: (c) => c.lateCancellations ?? 0,
        cell: (_, c) => Text(_format.number(c.lateCancellations ?? 0)),
      ),
      RecordColumn(
        id: 'no-shows',
        label: _l.deskCustomersColNoShows,
        numeric: true,
        staysBeside: false,
        sortKey: (c) => c.noShows ?? 0,
        cell: (_, c) => Text(_format.number(c.noShows ?? 0)),
      ),
    ],
    if (_open case final open?)
      RecordColumn(
        id: 'open',
        label: _l.invoicingColOpen,
        flex: 2,
        numeric: true,
        // one line per currency, never one sum across them
        cell: (_, c) => Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final e in (open[c.memberId] ?? const <String, int>{}).entries)
              Text(_format.moneyIn(e.key).formatMinor(e.value)),
          ],
        ),
      ),
  ];
}
