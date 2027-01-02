// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One customer of the studio's desk, beside the customers table on a large window and as a page of its own on a phone:
// their bookings, what they hold, and their invoices, each a tab of a declared list (DeskCustomerTab) a module adds its
// own to; a tab the reader may not read is not there. The desk's tasks stand under the pane (sell, grant) and on
// each pass held (freeze, give a session back), each offered only to whoever the server would let run it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/app_tab_bar.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/kit/bottom_action_bar.dart';
import '../../../core/ui/kit/record_pane_bar.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/business_date_provider.dart';
import '../../workspace/providers/workspace_providers.dart' show enabledFeaturesSyncProvider, joinedRecordsProvider, myPermissionsProvider;
import '../domain/session_desk_customers.dart';
import '../domain/session_desk_tasks.dart';
import '../providers/session_desk_customer_providers.dart';
import '../providers/session_holding_providers.dart';
import 'session_desk_task_sheets.dart';
import 'session_roster_words.dart' show rosterStateWords;
import 'session_subscription_end.dart';

/// The bookings of one customer and of the records joined into theirs, the latest first, for the pane's bookings tab.
@visibleForTesting
final deskCustomerBookingsProvider = FutureProvider.autoDispose
    .family<List<DeskCustomerBooking>, ({String workspaceId, String memberId})>(
      (ref, key) async {
        final port = ref.watch(deskCustomersPortProvider);
        final joined = await ref.watch(joinedRecordsProvider.future);
        final lists = await Future.wait([
          for (final id in joined.recordsOf(key.memberId)) port.bookingsOf(key.workspaceId, id),
        ]);
        return [for (final list in lists) ...list]..sort((a, b) => b.startsAt.compareTo(a.startsAt));
      },
      name: 'deskCustomerBookingsProvider',
    );

/// The tasks the reader may run on a customer now: their rights, with the session passes on.
Set<DeskTask> deskTasksOf(WidgetRef ref) => deskTasksFor(
  passesOn: ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.sessionPasses),
  held: ref.watch(myPermissionsProvider),
);

/// The customer [customer] of [workspaceId] with their tabs. [onClose] is set when the pane stands beside the table.
class DeskCustomerPane extends ConsumerWidget {
  /// [invoicesOf] draws the customer's invoices; the app gives it, and without it the invoices tab is not there. [details]
  /// is the way to their address and tax number, above the tabs; the app gives it too.
  const DeskCustomerPane({
    required this.workspaceId,
    required this.customer,
    this.onClose,
    this.invoicesOf,
    this.details,
    super.key,
  });

  final String workspaceId;
  final DeskCustomer customer;
  final VoidCallback? onClose;
  final Widget Function(String memberId)? invoicesOf;
  final Widget? details;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final invoices = invoicesOf;
    final tabs = [
      for (final t in deskCustomerTabsFor(ref.watch(myPermissionsProvider)))
        if (t != DeskCustomerTab.invoices || invoices != null) t,
    ];
    final tasks = deskTasksOf(ref);
    final key = (workspaceId: workspaceId, memberId: customer.memberId);
    final bar = recordPaneBar(
      context,
      title: customer.name,
      onClose: onClose,
      closeKey: const ValueKey('desk-customer-close'),
      bottom: tabs.isEmpty
          ? null
          : AppTabBar.bottom(
              context,
              tabs: [for (final t in tabs) AppTab(_tabLabel(l, t), key: ValueKey('desk-customer-tab-${t.name}'))],
            ),
    );
    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        key: const ValueKey('desk-customer-pane'),
        appBar: bar,
        // what is done to the customer stands under the pane, as wide as it is (the header keeps the whole name); the
        // tasks on a pass held stand on that pass
        bottomNavigationBar: switch ([
          for (final task in [DeskTask.grant, DeskTask.sell])
            if (tasks.contains(task)) task,
        ]) {
          final shown when shown.isNotEmpty => BottomActionBar(
            actions: [
              for (final task in shown)
                if (task == shown.last)
                  FilledButton(
                    key: ValueKey('desk-customer-${task.name}'),
                    onPressed: () => _run(context, ref, task),
                    child: Text(deskTaskLabel(l, task), textAlign: TextAlign.center),
                  )
                else
                  OutlinedButton(
                    key: ValueKey('desk-customer-${task.name}'),
                    onPressed: () => _run(context, ref, task),
                    child: Text(deskTaskLabel(l, task), textAlign: TextAlign.center),
                  ),
            ],
          ),
          _ => null,
        },
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ?details,
            Expanded(
              child: TabBarView(
                children: [
                  for (final t in tabs)
                    switch (t) {
                      DeskCustomerTab.bookings => _Bookings(read: key),
                      DeskCustomerTab.holds => _Holds(read: key, customer: customer, tasks: tasks),
                      DeskCustomerTab.invoices => SingleChildScrollView(
                        padding: AppSpacing.lgAll,
                        child: invoices?.call(customer.memberId),
                      ),
                      // the client records' module fills its slot; deskCustomerTabsFor never offers it before then
                      DeskCustomerTab.clientRecords => const SizedBox.shrink(),
                    },
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Runs the customer-level [task] (a sale or a grant) on this customer.
  void _run(BuildContext context, WidgetRef ref, DeskTask task) =>
      DeskTaskSheet.open(context, ref, task: task, workspaceId: workspaceId, customer: customer);

  static String _tabLabel(AppLocalizations l, DeskCustomerTab tab) => switch (tab) {
    DeskCustomerTab.bookings => l.membersTabBookings,
    DeskCustomerTab.holds => l.deskCustomerTabHolds,
    DeskCustomerTab.invoices => l.customerPageInvoices,
    DeskCustomerTab.clientRecords => l.membersTabClientRecord,
  };
}

/// The customer's session bookings, the latest first: the day, the service and how it went.
class _Bookings extends ConsumerWidget {
  const _Bookings({required this.read});

  final ({String workspaceId, String memberId}) read;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final format = businessClockFormatOf(context);
    return AsyncReadBody<List<DeskCustomerBooking>>(
      value: ref.watch(deskCustomerBookingsProvider(read)),
      isEmpty: (all) => all.isEmpty,
      onRetry: () => ref.invalidate(deskCustomerBookingsProvider(read)),
      data: (all) => all.isEmpty
          ? Center(child: Text(l.deskCustomerBookingsNone, key: const ValueKey('desk-customer-bookings-none')))
          : ListView(
              key: const ValueKey('desk-customer-bookings'),
              children: [
                for (final b in all)
                  ListTile(
                    key: ValueKey('desk-customer-booking-${b.id}'),
                    title: Text(b.service.isEmpty ? l.deskCustomerBookingUnnamed : b.service),
                    subtitle: Text('${format.dates(DateShape.weekdayDate).format(b.startsAt)} · ${_state(l, b)}'),
                  ),
              ],
            ),
    );
  }

  static String _state(AppLocalizations l, DeskCustomerBooking b) => switch (b) {
    DeskCustomerBooking(cancelled: true, cancelledLate: true) => l.deskCustomerBookingCancelledLate,
    DeskCustomerBooking(cancelled: true) => l.deskCustomerBookingCancelled,
    _ => rosterStateWords(l, b.state),
  };
}

/// What the customer holds now, each pass with the tasks on it: freeze it, give one of its sessions back; then their
/// monthly subscriptions, which whoever issues invoices may end.
class _Holds extends ConsumerWidget {
  const _Holds({required this.read, required this.customer, required this.tasks});

  final ({String workspaceId, String memberId}) read;
  final DeskCustomer customer;
  final Set<DeskTask> tasks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final format = businessClockFormatOf(context);
    final today = ref.watch(businessDateOfProvider)(ref.watch(clockProvider).now());
    final mayEnd = mayEndSubscriptions(
      passesOn: ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.sessionPasses),
      held: ref.watch(myPermissionsProvider),
    );
    bool nothing(SessionHoldings h) => h.heldOn(today).isEmpty && h.subscriptionsOn(today).isEmpty;
    return AsyncReadBody<SessionHoldings>(
      value: ref.watch(memberSessionHoldingsProvider(read)),
      isEmpty: nothing,
      onRetry: () => ref.invalidate(memberSessionHoldingsProvider(read)),
      data: (holdings) => nothing(holdings)
          ? Center(child: Text(l.deskCustomersNothingHeld, key: const ValueKey('desk-customer-holds-none')))
          : ListView(
              key: const ValueKey('desk-customer-holds'),
              children: [
                for (final e in holdings.heldOn(today)) ...[
                  ListTile(
                    key: ValueKey('desk-customer-held-${e.id}'),
                    title: Text(e.name),
                    subtitle: Text(_terms(l, format, e, today)),
                  ),
                  // the tasks on the pass under it, never beside it: a phone's width keeps both buttons whole
                  Padding(
                    padding: AppSpacing.lgH,
                    child: Wrap(
                      alignment: WrapAlignment.end,
                      children: [
                        for (final task in [DeskTask.freeze, DeskTask.giveBack])
                          if (tasks.contains(task))
                            TextButton(
                              key: ValueKey('desk-held-${task.name}-${e.id}'),
                              // a pass not in use now cannot be frozen; one without a session paid has none to give back
                              onPressed: (task == DeskTask.freeze ? e.currentOn(today) : e.uses.isNotEmpty)
                                  ? () => DeskTaskSheet.open(
                                      context,
                                      ref,
                                      task: task,
                                      workspaceId: read.workspaceId,
                                      customer: customer,
                                      entitlementId: e.id,
                                    )
                                  : null,
                              child: Text(deskTaskLabel(l, task)),
                            ),
                      ],
                    ),
                  ),
                ],
                for (final s in holdings.subscriptionsOn(today))
                  DeskSubscriptionTile(subscription: s, read: read, today: today, mayEnd: mayEnd),
              ],
            ),
    );
  }

  /// What is left of [e] and until when, and a freeze not over yet.
  static String _terms(AppLocalizations l, AppFormat format, HeldEntitlement e, DateTime today) => [
    if (e.state == HeldState.pending) l.sessionHeldPending,
    if (e.kind.counted && e.sessionsLeft != null) l.sessionHeldLeft(e.sessionsLeft!, e.sessions ?? e.sessionsLeft!),
    switch (e.validUntil) {
      null => l.sessionHeldOpenEnd,
      final until => l.sessionHeldUntil(format.calendarDay(until)),
    },
    for (final f in e.freezesFrom(today)) l.sessionHeldFrozen(format.calendarDay(f.from), format.calendarDay(f.to)),
  ].join('\n');
}
