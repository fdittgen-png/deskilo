// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The studio's customers at the desk: a records table of the people the business gives sessions to. The desk reads
// every customer with what they hold and until when, their last visit, their late cancellations and their no-shows; a
// practitioner reads their own clients with the last visit with them. The server decides which (the answer's scope),
// and a column a reader is not given is absent, never empty. The open amount per currency is the finance readers' own:
// it comes from the invoices as receivables, the read the members' table shows, never from the customers' read. A row of
// the desk's scope opens the customer's pane, and offers the desk's tasks the reader may run.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/list_detail_route.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/state/keeps_shown_people.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/storage/pane_width_store.dart';
import '../../../core/ui/adaptive/window_class.dart';
import '../../../core/ui/kit/list_detail_scaffold.dart';
import '../../../core/ui/kit/master_list_page.dart';
import '../../../core/ui/kit/page_more_menu.dart';
import '../../../core/ui/kit/records_table.dart';
import '../../../core/ui/loading_view.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/application/receivables.dart' show openByCustomer;
import '../../money/presentation/invoicing/invoicing_reads.dart' show invoicingReceivablesProvider;
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart' show currentWorkspaceProvider, myPermissionsProvider;
import '../domain/session_desk_customers.dart';
import '../domain/session_desk_tasks.dart';
import '../providers/session_desk_customer_providers.dart';
import 'appointment_book_button.dart' show offersBookingForClient;
import 'session_customer_pane.dart';
import 'session_desk_task_sheets.dart';
import 'session_sell_pass_sheet.dart';

/// Whether a person with [permissions] sees the open amount: the finance readers, as on the members' table.
bool _seesOpenAmount(Set<WorkspacePermission> permissions) =>
    permissions.contains(WorkspacePermission.viewFinances) || permissions.contains(WorkspacePermission.issueInvoices);

/// The action that makes a client, wherever the page's width puts it.
const _newClientKey = ValueKey('customers-new-client');

/// The studio's customers page: its title, the sentence for the reader's scope, the table, and the customer opened from
/// it -- beside the table on a large window, as the page below one. The customer is kept by the page, not by an address,
/// so a window dragged narrow and wide again keeps it open. Only the desk's scope opens a customer: a practitioner's
/// own clients are a list to read.
class SessionCustomersScreen extends ConsumerStatefulWidget {
  /// [invoicesOf] draws a customer's invoices in their pane; null leaves the invoices tab out.
  /// [detailsOf] draws the way to a customer's address and tax number and calls `saved` once they were changed.
  const SessionCustomersScreen({this.invoicesOf, this.detailsOf, super.key});

  final Widget Function(String memberId)? invoicesOf;
  final Widget Function(String workspaceId, DeskCustomer customer, VoidCallback saved)? detailsOf;

  @override
  ConsumerState<SessionCustomersScreen> createState() => _SessionCustomersScreenState();
}

class _SessionCustomersScreenState extends ConsumerState<SessionCustomersScreen> {
  /// The customer whose pane is open, by member id; null when none is.
  String? _open;

  void _close() => setState(() => _open = null);

  /// Books for a client, where a new one is named: the server makes a client only with their first booking. The table is
  /// read again on the way back, so whoever was made is in it.
  Future<void> _newClient() async {
    await context.push(Routes.sessionAppointmentForClient);
    if (mounted) ref.invalidate(deskCustomersProvider);
  }

  /// The page's main action: the sale for whoever [sells], else a new client for whoever [books], else none.
  ListNew? _mainAction(AppLocalizations l10n, String? workspaceId, {required bool sells, required bool books}) {
    if (sells) {
      return ListNew(
        key: const ValueKey('customers-sell'),
        label: l10n.deskTaskSell,
        onPressed: workspaceId == null ? null : () => showSellPassSheet(context, workspaceId: workspaceId),
      );
    }
    return books ? ListNew(key: _newClientKey, label: l10n.sessionClientNew, onPressed: _newClient) : null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    final read = workspaceId == null ? null : ref.watch(deskCustomersProvider(workspaceId)).shownRead(keep: ref.watch(keepsShownPeopleProvider));
    final scope = read?.value?.scope;
    final open = scope == DeskCustomerScope.all
        ? read?.value?.customers.where((c) => c.memberId == _open).firstOrNull
        : null; // empty-ok: a customer no longer in the answer closes their pane
    // below a large window the open customer is the page; the platform's Back closes it before leaving the page
    final asPage = open != null && !recordBesideList(context);
    Widget pane(DeskCustomer c) => DeskCustomerPane(
      workspaceId: workspaceId!,
      customer: c,
      onClose: _close,
      invoicesOf: widget.invoicesOf,
      // read again, so the table and the pane say the name that was just entered
      details: widget.detailsOf?.call(workspaceId, c, () => ref.invalidate(deskCustomersProvider)),
    );
    final sells = deskTasksOf(ref).contains(DeskTask.sell);
    final books = offersBookingForClient(ref);
    final page = MasterListPage(
      title: l10n.deskCustomersTitle,
      // the sentence follows what the server gave: a practitioner is told the table holds their own clients
      intro: scope == DeskCustomerScope.own ? l10n.deskCustomersOwnIntro : l10n.deskCustomersIntro,
      create: _mainAction(l10n, workspaceId, sells: sells, books: books),
      actions: [
        if (sells && books)
          if (WindowClass.of(context) == WindowClass.compact)
            PageMoreMenu(
              key: const ValueKey('customers-more'),
              entries: [PageMoreEntry(key: _newClientKey, label: l10n.sessionClientNew, onSelected: _newClient)],
            )
          else
            TextButton(key: _newClientKey, onPressed: _newClient, child: Text(l10n.sessionClientNew)),
        HelpDot(l10n.deskCustomersTitle, anchor: HelpAnchor.sessionCustomers),
      ],
      table: workspaceId == null || read == null
          ? const LoadingView()
          : ListDetailScaffold(
              id: 'session-customers',
              paneStore: ref.watch(paneWidthStoreProvider),
              list: DeskCustomersTable(
                read: read,
                open: _seesOpenAmount(ref.watch(myPermissionsProvider))
                    ? openByCustomer(ref.watch(invoicingReceivablesProvider))
                    : null,
                onRetry: () => ref.invalidate(deskCustomersProvider(workspaceId)),
                onOpen: scope == DeskCustomerScope.all ? (c) => setState(() => _open = c.memberId) : null,
                tasks: deskTasksOf(ref),
                workspaceId: workspaceId,
              ),
              selected: asPage ? null : open?.memberId,
              onClose: _close,
              // the pane may outlive its customer by the frames of its closing
              detail: (context, id) => open == null || open.memberId != id ? const SizedBox.shrink() : pane(open),
            ),
    );
    return PopScope(
      canPop: !asPage,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          // the table stays built under a customer shown as the page: its filter and scroll are there on the way back
          Offstage(offstage: asPage, child: ExcludeFocus(excluding: asPage, child: page)),
          if (asPage) Positioned.fill(child: pane(open)),
        ],
      ),
    );
  }
}

/// The customers as a records table, cards on a phone. Used by [SessionCustomersScreen]; a widget of its own so the
/// columns can be checked for each scope and each right without the page around it.
@visibleForTesting
class DeskCustomersTable extends ConsumerWidget {
  /// [open] is what each customer owes per currency, or null when the reader may not see it: the column is then absent.
  /// [onOpen] opens a customer's pane, null when the reader opens none; [tasks] are the desk's tasks the reader may run
  /// from a row, on the customers of [workspaceId].
  const DeskCustomersTable({
    required this.read,
    required this.open,
    required this.onRetry,
    this.onOpen,
    this.tasks = const {},
    this.workspaceId,
    super.key,
  });

  final AsyncValue<DeskCustomers> read;
  final Map<String, Map<String, int>>? open;
  final VoidCallback onRetry;
  final ValueChanged<DeskCustomer>? onOpen;
  final Set<DeskTask> tasks;
  final String? workspaceId;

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
      nameOf: (c) => c.name,
      searchText: (c) => c.name,
      // a practitioner's row opens nothing: their own clients are a list to read
      onOpen: onOpen ?? (_) {},
      rowActions: switch (workspaceId) {
        final ws? when desk && tasks.isNotEmpty => (c) => [
          // a pass held is frozen, or given a session back, from the row too: the task asks which pass
          for (final task in DeskTask.values)
            if (tasks.contains(task))
              RecordAction<DeskCustomer>(
                id: 'desk-${task.name}',
                label: deskTaskLabel(context.l10n, task),
                icon: switch (task) {
                  DeskTask.sell => Icons.point_of_sale_outlined,
                  DeskTask.grant => Icons.card_giftcard_outlined,
                  DeskTask.freeze => Icons.ac_unit_outlined,
                  DeskTask.giveBack => Icons.undo_outlined,
                },
                onRun: (c) => DeskTaskSheet.open(context, ref, task: task, workspaceId: ws, customer: c),
              ),
        ],
        _ => null,
      },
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
      sortKey: (c) => c.name,
      cell: (_, c) => Text(c.name, overflow: TextOverflow.ellipsis),
    ),
    if (desk) ...[
      RecordColumn(id: 'holds', label: _l.deskCustomersColHolds, rank: 1, flex: 3, cell: (_, c) => Text(holds(c))),
      RecordColumn(
        id: 'until',
        label: _l.deskCustomersColUntil,
        kind: RecordColumnKind.date,
        rank: 3,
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
      kind: RecordColumnKind.date,
      rank: 2,
      flex: 2,
      sortKey: (c) => c.lastVisit ?? DateTime(0),
      cell: (_, c) => Text(visit(c)),
    ),
    if (desk) ...[
      RecordColumn(
        id: 'late',
        label: _l.deskCustomersColLate,
        kind: RecordColumnKind.number,
        rank: 4,
        staysBeside: false,
        sortKey: (c) => c.lateCancellations ?? 0,
        cell: (_, c) => Text(_format.number(c.lateCancellations ?? 0)),
      ),
      RecordColumn(
        id: 'no-shows',
        label: _l.deskCustomersColNoShows,
        kind: RecordColumnKind.number,
        rank: 5,
        staysBeside: false,
        sortKey: (c) => c.noShows ?? 0,
        cell: (_, c) => Text(_format.number(c.noShows ?? 0)),
      ),
    ],
    if (_open case final open?)
      RecordColumn(
        id: 'open',
        label: _l.invoicingColOpen,
        kind: RecordColumnKind.number,
        rank: 0,
        flex: 2,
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
