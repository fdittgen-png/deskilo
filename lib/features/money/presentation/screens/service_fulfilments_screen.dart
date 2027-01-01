// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4178 (F4) -- the engagements of the services ordered, on a screen of their
// own (`/money/engagements`): a table at the desk -- what was ordered, how much,
// for whom, where it came from, where it stands, its last step and the invoices
// it is billed on -- and a card per engagement on a phone. A row opens its
// engagement at its address, `/money/engagements/<id>`, beside the table on a
// large window and as a page of its own below it. A list that could not be read
// says so: it is never shown as "none". The right to issue invoices opens the
// New engagement door.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/storage/pane_width_store.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../core/ui/kit/bottom_action_bar.dart';
import '../../../../core/ui/kit/list_detail_scaffold.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../domain/billing_customer.dart';
import '../../domain/service_fulfilment.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/service_fulfilment_providers.dart';
import '../engagements/direct_engagement_sheet.dart';
import '../engagements/engagement_text.dart';
import '../quotes/quote_text.dart';
import 'money_view_data.dart';
import 'service_fulfilment_screen.dart';

/// The list's address; an engagement opens at `<this>/<id>`.
const String _listPath = '/money/engagements';

class ServiceFulfilmentsScreen extends ConsumerWidget {
  const ServiceFulfilmentsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = MoneyViewData.gates(ref).workspace;
    final canIssue = MoneyViewData.mayIssueInvoices(ref);
    final add = canIssue && workspace != null ? () => _new(context, ref, workspace.id) : null;
    const addKey = ValueKey('engagement-new');
    // On a phone the worded main action has no room beside the title: it stands in the bar under the thumb.
    final addBelow = WindowClass.of(context) == WindowClass.compact;
    return Scaffold(
      appBar: pageBar(
        context,
        title: l10n.engagementsTitle,
        actions: [
          if (add != null && !addBelow) pageBarAction(key: addKey, label: l10n.engagementsNew, onPressed: add),
          HelpDot(l10n.engagementsTitle, anchor: MoneyHelpAnchor.moneyEngagements),
        ],
      ),
      bottomNavigationBar: add != null && addBelow
          ? BottomActionBar(actions: [FilledButton(key: addKey, onPressed: add, child: Text(l10n.engagementsNew))])
          : null,
      body: workspace == null ? MoneyViewData.workspaceStandIn(ref) : _Engagements(workspaceId: workspace.id),
    );
  }

  Future<void> _new(BuildContext context, WidgetRef ref, String workspaceId) async {
    // #4628 -- the customers are read before the sheet opens: a failure is said, and with none the sheet leads to them
    final List<BillingParty> customers;
    try {
      // #4642 -- an archived customer is offered for nothing new
      customers = [
        for (final c in await ref.read(billingCustomersProvider(workspaceId).future))
          if (!c.archived) c,
      ];
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the customers of a new engagement were not read', error: e, stackTrace: st);
      if (context.mounted) {
        AppSnack.error(
          context,
          context.l10n.readStateFailed,
          action: SnackBarAction(key: const ValueKey('engagement-new-retry'), label: context.l10n.commonRetry, onPressed: () => _new(context, ref, workspaceId)),
        );
      }
      return;
    }
    if (!context.mounted) return;
    if (customers.isEmpty) {
      AppSnack.info(
        context,
        context.l10n.engagementsNoCustomer,
        action: SnackBarAction(key: const ValueKey('engagement-new-customers'), label: context.l10n.billingCustomersTitle, onPressed: () => context.push(Routes.moneyCustomers)),
      );
      return;
    }
    final made = await showDirectEngagementSheet(
      context,
      commands: ref.read(serviceFulfilmentCommandProvider),
      workspaceId: workspaceId,
      customers: customers,
    );
    if (made == null || !context.mounted) return;
    ref.invalidate(serviceFulfilmentsProvider(workspaceId));
    // #4638 -- the engagement just added is the one on screen
    openRecord(context, _listPath, made);
  }
}

/// The engagements with the open one beside them on a large window.
class _Engagements extends ConsumerWidget {
  const _Engagements({required this.workspaceId});

  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final paneStore = ref.watch(paneWidthStoreProvider);
    final names = quoteCustomerNames(
      ref.watch(billingCustomersProvider(workspaceId)).shownRead(keep: ref.watch(keepsShownPeopleProvider)).value ?? const [], // empty-ok: the names only label the rows
    );
    final list = AsyncReadBody(
      value: ref.watch(serviceFulfilmentsProvider(workspaceId)),
      isEmpty: (items) => items.isEmpty,
      refusal: (error) => error is FulfilmentRefusal ? engagementRefusalText(l10n, error) : null,
      retryKey: const ValueKey('engagements-retry'),
      onRetry: () => ref.invalidate(serviceFulfilmentsProvider(workspaceId)),
      data: (items) => _EngagementsTable(items: items, names: names, onOpen: (id) => openRecord(context, _listPath, id)),
    );
    return OpenRecord(
      listPath: _listPath,
      builder: (context, id) => ListDetailScaffold(
        id: 'engagements',
        paneStore: paneStore,
        list: list,
        selected: recordBesideList(context) ? id : null,
        onClose: () => closeRecord(context, _listPath),
        onMove: (id) => moveToRecord(context, _listPath, id),
        detail: (context, id) => ServiceFulfilmentScreen(
          key: ValueKey('engagement-record-$id'),
          fulfilmentId: id,
          onClose: () => closeRecord(context, _listPath),
        ),
      ),
    );
  }
}

/// The engagements as a table, cards on a phone. [names] are the customers' names by their id.
class _EngagementsTable extends StatelessWidget {
  const _EngagementsTable({required this.items, required this.names, required this.onOpen});

  final List<ServiceFulfilment> items;
  final Map<String, String> names;
  final ValueChanged<String> onOpen;

  String _customer(ServiceFulfilment e) => names[e.subjectId] ?? ''; // empty-ok: a customer not read yet leaves its cell empty

  /// The day of the last step taken, when one is known.
  static DateTime? _lastStep(ServiceFulfilment e) => e.history.lastOrNull?.at;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return RecordsTable<ServiceFulfilment>(
      tableId: 'engagements',
      rows: items,
      keyOf: (e) => e.id,
      // what is ordered, for whom, and the references it is known by: its quote's and its invoices'
      searchText: (e) => [e.scope.description, _customer(e), ?e.quote?.reference, for (final i in e.invoices) i.number].join(' '),
      onOpen: (e) => onOpen(e.id),
      empty: EmptyState(
        key: const ValueKey('engagements-empty'),
        icon: Icons.assignment_turned_in_outlined,
        title: l10n.engagementsEmpty,
        subtitle: l10n.engagementsIntro,
      ),
      chips: [
        for (final state in FulfilmentState.values)
          RecordChip(id: state.wire, label: engagementStateLabel(l10n, state), keeps: (e) => e.state == state),
      ],
      columns: _columns(context),
      // The card says what the row says first: how much of what, for whom and from where, and where it stands.
      cardBuilder: (context, e) => ListTile(
        key: ValueKey('engagement-row-${e.id}'),
        title: Text(engagementScopeLine(context, e.scope)),
        subtitle: Text([_customer(e), engagementSourceLine(l10n, e)].where((p) => p.isNotEmpty).join(' · ')),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpacing.xs,
          children: [
            engagementStateChip(l10n, e.state, key: ValueKey('engagement-state-${e.id}')),
            const Icon(Icons.chevron_right),
          ],
        ),
      ),
    );
  }

  List<RecordColumn<ServiceFulfilment>> _columns(BuildContext context) {
    final l10n = context.l10n;
    return [
      RecordColumn(
        id: 'what',
        label: l10n.engagementFieldDescription,
        flex: 4,
        hideable: false,
        sortKey: (e) => e.scope.description,
        cell: (_, e) => Text(e.scope.description, key: ValueKey('engagement-row-${e.id}'), overflow: TextOverflow.ellipsis),
      ),
      RecordColumn(
        id: 'quantity',
        label: l10n.standaloneInvoiceLineQuantity,
        kind: RecordColumnKind.number,
        rank: 1,
        flex: 2,
        staysBeside: false,
        cell: (context, e) => Text(engagementQuantity(context, e.scope)),
      ),
      RecordColumn(
        id: 'customer',
        label: l10n.invoicingColCustomer,
        rank: 0,
        flex: 3,
        staysBeside: false,
        sortKey: _customer,
        cell: (_, e) => Text(_customer(e), overflow: TextOverflow.ellipsis),
      ),
      RecordColumn(
        id: 'source',
        label: l10n.taxRefSource,
        rank: 4,
        flex: 3,
        staysBeside: false,
        shownFrom: WindowClass.expanded,
        cell: (_, e) => Text(engagementSourceLine(l10n, e), overflow: TextOverflow.ellipsis),
      ),
      RecordColumn(
        id: 'state',
        label: l10n.invoicingColStatus,
        kind: RecordColumnKind.state,
        rank: 0,
        flex: 2,
        sortKey: (e) => e.state.index,
        cell: (_, e) => Align(
          alignment: AlignmentDirectional.centerStart,
          child: engagementStateChip(l10n, e.state, key: ValueKey('engagement-state-${e.id}')),
        ),
      ),
      RecordColumn(
        id: 'last-step',
        label: l10n.engagementLastStep,
        kind: RecordColumnKind.date,
        rank: 2,
        flex: 2,
        staysBeside: false,
        shownFrom: WindowClass.expanded,
        sortKey: (e) => _lastStep(e) ?? DateTime(0),
        cell: (context, e) => Text(switch (_lastStep(e)) {
          final at? => engagementDate(context, at),
          null => '',
        }),
      ),
      RecordColumn(
        id: 'invoiced',
        label: l10n.engagementBilledOn,
        rank: 3,
        flex: 3,
        staysBeside: false,
        shownFrom: WindowClass.expanded,
        cell: (_, e) => Text([for (final i in e.invoices) i.number].join(', '), overflow: TextOverflow.ellipsis),
      ),
    ];
  }
}
